import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/blocked_user_model.dart';
import '../models/user_model.dart';
import '../models/direct_chat_message_model.dart';
import '../models/direct_connection_model.dart';
import 'chat_encryption_service.dart';
import 'chat_local_storage_service.dart';
import 'cloudflare_auth_service.dart';
import 'cloudflare_db_service.dart';
import 'go_relay_service.dart';
import 'app_notification_service.dart';
import 'app_sound_service.dart';
import 'chat_privacy_service.dart';
import 'chat_seed_service.dart';

/// High-Speed Direct Chat Engine powered strictly by Go Server Relay & Local Phone Storage
/// 1. Messages are End-to-End Encrypted (E2EE)
/// 2. Messages are transferred via Go Server WebSocket (Zero permanent database storage on server)
/// 3. Offline messages are held in server memory buffer and auto-delivered when user reconnects
/// 4. All chats, history, and media are saved permanently in phone local storage
class DirectChatService {
  static final DirectChatService instance = DirectChatService();
  static void Function(String userId, String? newName, String? newPhoto)? onGlobalUserProfileUpdated;
  /// WhatsApp-style time duration limit for "Delete for everyone" (48 hours)
  static const Duration deleteForEveryoneLimit = Duration(hours: 48);

  final GoRelayService _relay = GoRelayService.instance;

  final Map<String, List<DirectChatMessageModel>> _chatMemoryCache = {};
  final Map<String, Future<List<DirectChatMessageModel>>> _loadingFutures = {};
  static int _uniqueMessageCounter = 0;

  static String generateMessageId(String prefix) {
    final counter = ++_uniqueMessageCounter;
    final now = DateTime.now();
    return "${prefix}_${now.millisecondsSinceEpoch}_${now.microsecondsSinceEpoch}_$counter";
  }

  final List<DirectConnectionModel> _connectionsCache = [];
  String? _activeChatId;
  bool _isAppInForeground = true;
  bool get isAppInForeground => _isAppInForeground;
  bool _isViewingLatestMessages = false;

  final _connectionsStreamController =
      StreamController<List<DirectConnectionModel>>.broadcast();
  final Map<String, StreamController<List<DirectChatMessageModel>>>
      _chatStreamControllers = {};

  StreamSubscription? _incomingMessagesSub;
  StreamSubscription? _offlineMessagesSub;
  StreamSubscription? _messageStatusSub;
  StreamSubscription? _presenceSub;
  final Map<String, Timer> _typingTimers = {};
  final Map<String, Timer> _presenceOfflineTimers = {};
  Timer? _outboxTimer;
  Timer? _disappearingPurgeTimer;
  bool _isSyncingOutbox = false;
  static const String _mainIsolatePortName = 'direct_chat_main_isolate_port';
  ReceivePort? _mainIsolateReceivePort;

  // ⏱️ Ephemeral Persistent Cache (Survives app restarts & process kills)
  static final Map<String, DateTime> _ephemeralExpiryMemoryCache = {};
  static final Map<String, bool> _ephemeralConsumedMemoryCache = {};
  static bool _hasLoadedEphemeralPrefs = false;

  static Future<void> _ensureEphemeralPrefsLoaded() async {
    if (_hasLoadedEphemeralPrefs) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final key in prefs.getKeys()) {
        if (key.startsWith('ephem_exp_')) {
          final msgId = key.substring('ephem_exp_'.length);
          final val = prefs.getString(key);
          if (val != null) {
            final dt = DateTime.tryParse(val);
            if (dt != null) {
              _ephemeralExpiryMemoryCache[msgId] = dt;
            }
          }
        } else if (key.startsWith('ephem_consumed_')) {
          final msgId = key.substring('ephem_consumed_'.length);
          _ephemeralConsumedMemoryCache[msgId] = true;
        }
      }
      _hasLoadedEphemeralPrefs = true;
    } catch (e) {
      debugPrint("Error loading ephemeral prefs: $e");
    }
  }

  static DateTime? getEphemeralExpiry(String messageId, [DirectChatMessageModel? message]) {
    if (_ephemeralExpiryMemoryCache.containsKey(messageId)) {
      return _ephemeralExpiryMemoryCache[messageId];
    }
    final raw = message?.extraData?['timerExpiresAt'] as String?;
    if (raw != null) {
      final dt = DateTime.tryParse(raw);
      if (dt != null) {
        _ephemeralExpiryMemoryCache[messageId] = dt;
        return dt;
      }
    }
    return null;
  }

  static bool isEphemeralConsumed(String messageId, [DirectChatMessageModel? message]) {
    if (_ephemeralConsumedMemoryCache[messageId] == true) return true;
    final exp = getEphemeralExpiry(messageId, message);
    if (exp != null && DateTime.now().isAfter(exp)) {
      _ephemeralConsumedMemoryCache[messageId] = true;
      return true;
    }
    if (message?.extraData?['isConsumed'] == true) return true;
    return false;
  }

  static void setEphemeralExpiry(String messageId, DateTime expiresAt) {
    _ephemeralExpiryMemoryCache[messageId] = expiresAt;
    unawaited(() async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('ephem_exp_$messageId', expiresAt.toIso8601String());
      } catch (_) {}
    }());
  }

  static void setEphemeralConsumed(String messageId) {
    _ephemeralConsumedMemoryCache[messageId] = true;
    unawaited(() async {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('ephem_consumed_$messageId', true);
      } catch (_) {}
    }());
  }

  DirectChatService() {
    _initListeners();
  }

  /// Update foreground lifecycle state
  void setAppInForeground(bool isForeground) {
    if (_isAppInForeground == isForeground) return;
    _isAppInForeground = isForeground;
    final myUid = _relay.currentUser?.uid ?? '';
    if (isForeground) {
      _relay.reconnectImmediately();
      if (myUid.isNotEmpty) {
        unawaited(broadcastPresence(myUid, true));
        unawaited(probeAllPeersPresence(myUid));
      }
      unawaited(syncPendingOutboxMessages());
      unawaited(syncPendingMessagesFromCloud());
    } else {
      if (myUid.isNotEmpty) {
        unawaited(broadcastPresence(myUid, false));
      }
      // Give socket a brief 800ms buffer to deliver the offline presence packet before pausing socket
      Future.delayed(const Duration(milliseconds: 800), () {
        if (!_isAppInForeground) {
          _relay.pauseConnection();
        }
      });
    }
  }

  /// Updates whether the active chat screen is currently scrolled to bottom / viewing newest messages
  void setViewingLatestMessages(bool isViewing, {String? chatId}) {
    _isViewingLatestMessages = isViewing;
    if (chatId != null && isViewing) {
      _activeChatId = chatId;
    }
  }

  /// Check if the user is currently inside this specific chat screen in foreground
  /// (regardless of scroll position — used to suppress notifications while inside the chat).
  bool isInsideChatScreen(String chatId, [String? senderId]) {
    if (!_isAppInForeground || _activeChatId == null) {
      return false;
    }
    if (_activeChatId == chatId) return true;
    final activeCanon = DirectConnectionModel.canonicalize(_activeChatId!);
    final targetCanon = DirectConnectionModel.canonicalize(chatId);
    if (activeCanon.isNotEmpty && activeCanon == targetCanon) return true;

    final myUid = _relay.currentUser?.uid ?? '';
    if (myUid.isNotEmpty && senderId != null && senderId.isNotEmpty) {
      final canonicalId = DirectConnectionModel.getCanonicalId(myUid, senderId);
      if (_activeChatId == canonicalId || activeCanon == canonicalId) return true;
    }
    if (senderId != null && senderId.isNotEmpty && _activeChatId!.contains(senderId)) {
      return true;
    }
    return false;
  }

  /// Check if the user is actively viewing this specific chat in foreground at the latest messages
  bool isCurrentlyViewingChat(String chatId, [String? senderId]) {
    if (!_isViewingLatestMessages) return false;
    return isInsideChatScreen(chatId, senderId);
  }

  /// Sets or clears the active chat screen currently viewed by the user
  void setActiveChat(String? chatId) {
    _activeChatId = chatId;
    if (chatId == null) {
      _isViewingLatestMessages = false;
    }
    if (chatId != null && chatId.isNotEmpty) {
      unawaited(purgeExpiredMessages(specificChatId: chatId));
      unawaited(syncPendingOutboxMessages(specificChatId: chatId));
      unawaited(syncPendingMessagesFromCloud());
    }
  }

  /// Cleanly resets all in-memory chat and connection state on user logout
  void resetSession() {
    _disappearingPurgeTimer?.cancel();
    _chatMemoryCache.clear();
    _connectionsCache.clear();
    _activeChatId = null;
    _isViewingLatestMessages = false;
    for (final timer in _typingTimers.values) {
      timer.cancel();
    }
    _typingTimers.clear();
    for (final timer in _presenceOfflineTimers.values) {
      timer.cancel();
    }
    _presenceOfflineTimers.clear();
  }

  void _onRelayConnectionChange() {
    if (_relay.isConnected) {
      final myUid = _relay.currentUser?.uid ?? '';
      if (myUid.isNotEmpty && _isAppInForeground) {
        unawaited(broadcastPresence(myUid, true));
        unawaited(probeAllPeersPresence(myUid));
      }
      unawaited(syncPendingOutboxMessages());
      unawaited(syncPendingMessagesFromCloud());
    }
  }

  void _startOutboxWorker() {
    _outboxTimer?.cancel();
    // Smart polling: flush outbox and sync message delivery/read status from Cloudflare D1.
    // 15s interval keeps overhead low while ensuring sent messages transition to double-tick if peer received in background.
    _outboxTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (_relay.isConnected) {
        unawaited(syncPendingOutboxMessages());
        if (_activeChatId != null && _activeChatId!.isNotEmpty) {
          unawaited(syncPendingMessageStatuses(specificChatId: _activeChatId));
        }
      } else {
        unawaited(syncPendingMessagesFromCloud());
        unawaited(syncPendingOutboxMessages());
        if (_activeChatId != null && _activeChatId!.isNotEmpty) {
          unawaited(syncPendingMessageStatuses(specificChatId: _activeChatId));
        }
      }
    });
  }

  void _initListeners() {
    _initMainIsolatePort();
    unawaited(_ensureEphemeralPrefsLoaded());
    _relay.isConnectedNotifier.addListener(_onRelayConnectionChange);
    _startOutboxWorker();
    _startDisappearingMessagePurgeWorker();

    // Hook outbox flushed callback: transition messages from sending (loading) to sent (tick)
    GoRelayService.onOutboxMessageFlushed = (chatId, messageId) {
      markMessageAsSentLocally(chatId, messageId);
      unawaited(AppSoundService.playMessageSentSound());
    };
    ChatPrivacyService.instance.init();
    ChatPrivacyService.instance.onPrivacyChanged = () {
      final myUid = _relay.currentUser?.uid ?? '';
      if (myUid.isNotEmpty) {
        unawaited(broadcastPresence(myUid, _isAppInForeground));
      }
      if (!_connectionsStreamController.isClosed) {
        _connectionsStreamController.add(List.of(_connectionsCache));
      }
    };

    // Listen to real-time incoming messages from Go Server
    _incomingMessagesSub = _relay.chatMessageStream.listen((msg) async {
      await _handleIncomingMessage(msg);
    });

    // Listen to store-and-forward offline messages delivered upon reconnect
    _offlineMessagesSub =
        _relay.offlineMessagesDeliveredStream.listen((messages) async {
      for (final msg in messages) {
        await _handleIncomingMessage(msg, isOfflineSync: true);
      }
    });

    // Listen to message status updates (delivered, read, user_typing)
    _messageStatusSub = _relay.messageStatusStream.listen((statusMap) async {
      final event = statusMap['event']?.toString() ?? statusMap['status']?.toString() ?? '';
      final chatId = statusMap['chatId']?.toString() ?? statusMap['connectionId']?.toString() ?? '';
      final msgId = statusMap['id']?.toString() ?? statusMap['messageId']?.toString() ?? '';
      final myUid = _relay.currentUser?.uid ?? '';
      final peerId = statusMap['senderId']?.toString() ?? statusMap['readBy']?.toString() ?? statusMap['userId']?.toString() ?? '';

      // ── Handle User Typing ──────────────────────────────────────────
      if (event == 'user_typing' || statusMap.containsKey('isTyping')) {
        final connId = chatId.isNotEmpty ? chatId : (statusMap['connectionId']?.toString() ?? '');
        final userId = statusMap['userId']?.toString() ?? statusMap['senderId']?.toString() ?? '';
        final isTyping = statusMap['isTyping'] == true;
        if (connId.isEmpty || userId.isEmpty) return;

        if (_connectionsCache.isEmpty) {
          final loaded = await ChatLocalStorageService.loadLocalCachedConnections();
          // Reset typing — ephemeral state must never survive from disk
          _connectionsCache.addAll(
            loaded.map((c) => c.copyWith(user1Typing: false, user2Typing: false)).toList(),
          );
        }

        final idx = _connectionsCache.indexWhere((c) => c.connectionId == connId ||
            (myUid.isNotEmpty && userId.isNotEmpty && c.connectionId == DirectConnectionModel.getCanonicalId(myUid, userId)));
        if (idx >= 0) {
          final targetConnId = _connectionsCache[idx].connectionId;
          _connectionsCache[idx] = _connectionsCache[idx].copyWithUserTyping(
            userId: userId,
            isTyping: isTyping,
          );
          _connectionsStreamController.add(List.of(_connectionsCache));

          // Auto-reset typing after 4 seconds to prevent stuck indicator on disconnect
          _typingTimers[targetConnId]?.cancel();
          if (isTyping) {
            _typingTimers[targetConnId] = Timer(const Duration(seconds: 4), () {
              final curIdx = _connectionsCache.indexWhere((c) => c.connectionId == targetConnId);
              if (curIdx >= 0) {
                _connectionsCache[curIdx] = _connectionsCache[curIdx].copyWithUserTyping(
                  userId: userId,
                  isTyping: false,
                );
                _connectionsStreamController.add(List.of(_connectionsCache));
              }
            });
          }
        }
        return;
      }

      // ── Handle Disappearing Messages Timer Sync ────────────────────────
      if (event == 'disappearing_timer' || statusMap.containsKey('timerHours')) {
        final connId = chatId.isNotEmpty ? chatId : (statusMap['connectionId']?.toString() ?? '');
        final timerHours = int.tryParse(statusMap['timerHours']?.toString() ?? '0') ?? 0;
        if (connId.isNotEmpty) {
          await _ensureConnectionsLoaded();
          final idx = _connectionsCache.indexWhere((c) =>
              c.connectionId == connId ||
              (myUid.isNotEmpty && peerId.isNotEmpty &&
                  c.connectionId == DirectConnectionModel.getCanonicalId(myUid, peerId)));
          if (idx >= 0) {
            final conn = _connectionsCache[idx];
            _connectionsCache[idx] = conn.copyWith(disappearingTimerHours: timerHours);
            await ChatLocalStorageService.cacheConnectionsLocally(_connectionsCache);
            _connectionsStreamController.add(List.of(_connectionsCache));

            // Systematic system notice in chat for receiver
            final peerName = conn.getOtherUserName(myUid);
            final durationStr = timerHours == 0
                ? "off"
                : (timerHours == 24 ? "24 hours" : (timerHours == 168 ? "7 days" : (timerHours == 2160 ? "90 days" : "$timerHours hours")));
            final noticeText = timerHours == 0
                ? "⏱️ $peerName turned off disappearing messages"
                : "⏱️ $peerName changed disappearing messages timer to $durationStr";

            final sysNotice = DirectChatMessageModel(
              id: generateMessageId('sys'),
              chatId: conn.connectionId,
              senderId: peerId,
              senderName: peerName,
              receiverId: myUid,
              text: noticeText,
              type: DirectMessageType.systemNotice,
              timestamp: DateTime.now(),
              status: MessageDeliveryStatus.read,
            );
            final currentMsgs = await _getOrLoadMessages(conn.connectionId);
            currentMsgs.add(sysNotice);
            _chatMemoryCache[conn.connectionId] = currentMsgs;
            _getChatController(conn.connectionId).add(List.of(currentMsgs));
            unawaited(ChatLocalStorageService.cacheMessagesLocally(
              chatId: conn.connectionId,
              messages: currentMsgs,
            ));
          }
        }
        return;
      }

      // ── Handle User Blocked Event ──────────────────────────────────────────
      if (event == 'user_blocked') {
        final connId = chatId.isNotEmpty ? chatId : (statusMap['connectionId']?.toString() ?? '');
        final blockedBy = statusMap['blockedBy']?.toString() ?? peerId;
        if (connId.isNotEmpty) {
          await _ensureConnectionsLoaded();
          final idx = _connectionsCache.indexWhere((c) =>
              c.connectionId == connId ||
              (myUid.isNotEmpty && peerId.isNotEmpty &&
                  c.connectionId == DirectConnectionModel.getCanonicalId(myUid, peerId)));
          if (idx >= 0) {
            _connectionsCache[idx] = _connectionsCache[idx].copyWith(
              status: 'blocked',
              blockedBy: blockedBy,
            );
            await ChatLocalStorageService.cacheConnectionsLocally(_connectionsCache);
            _connectionsStreamController.add(List.of(_connectionsCache));
          }
        }
        return;
      }

      // ── Handle User Unblocked Event ────────────────────────────────────────
      if (event == 'user_unblocked') {
        final connId = chatId.isNotEmpty ? chatId : (statusMap['connectionId']?.toString() ?? '');
        if (connId.isNotEmpty) {
          await _ensureConnectionsLoaded();
          final idx = _connectionsCache.indexWhere((c) =>
              c.connectionId == connId ||
              (myUid.isNotEmpty && peerId.isNotEmpty &&
                  c.connectionId == DirectConnectionModel.getCanonicalId(myUid, peerId)));
          if (idx >= 0) {
            _connectionsCache[idx] = _connectionsCache[idx].copyWith(
              status: 'connected',
              blockedBy: '',
            );
            await ChatLocalStorageService.cacheConnectionsLocally(_connectionsCache);
            _connectionsStreamController.add(List.of(_connectionsCache));
          }
        }
        return;
      }

      // ── Handle Toggle Reaction ──────────────────────────────────────────
      if (event == 'toggle_reaction' && msgId.isNotEmpty) {
        final emoji = statusMap['emoji']?.toString() ?? '';
        final reactionUserId = statusMap['userId']?.toString() ?? peerId;
        final matchingChatIds = <String>{};
        if (chatId.isNotEmpty) matchingChatIds.add(chatId);
        if (myUid.isNotEmpty && peerId.isNotEmpty) {
          matchingChatIds.add(DirectConnectionModel.getCanonicalId(myUid, peerId));
          matchingChatIds.add("${myUid}_$peerId");
          matchingChatIds.add("${peerId}_$myUid");
        }
        for (final cId in matchingChatIds) {
          final messages = await _getOrLoadMessages(cId);
          final idx = messages.indexWhere((m) => m.id == msgId);
          if (idx >= 0) {
            final existingMap = Map<String, String>.from(messages[idx].reactions);
            if (existingMap[reactionUserId] == emoji) {
              existingMap.remove(reactionUserId);
            } else {
              existingMap[reactionUserId] = emoji;
            }
            messages[idx] = messages[idx].copyWith(reactions: existingMap);
            _chatMemoryCache[cId] = messages;
            _getChatController(cId).add(List.of(messages));
            unawaited(ChatLocalStorageService.cacheMessagesLocally(
              chatId: cId,
              messages: messages,
            ));
          }
        }
        return;
      }

      // ── Handle Ephemeral / View Once Consumed ─────────────────────────
      if (event == 'consume_ephemeral' && msgId.isNotEmpty) {
        final matchingChatIds = <String>{};
        if (chatId.isNotEmpty) matchingChatIds.add(chatId);
        if (myUid.isNotEmpty && peerId.isNotEmpty) {
          matchingChatIds.add(DirectConnectionModel.getCanonicalId(myUid, peerId));
          matchingChatIds.add("${myUid}_$peerId");
          matchingChatIds.add("${peerId}_$myUid");
        }
        matchingChatIds.addAll(_chatMemoryCache.keys);
        for (final c in _connectionsCache) {
          matchingChatIds.add(c.connectionId);
        }

        for (final cId in matchingChatIds) {
          final messages = await _getOrLoadMessages(cId);
          final idx = messages.indexWhere((m) => m.id == msgId);
          if (idx >= 0) {
            final existing = messages[idx];
            final updatedExtra = Map<String, dynamic>.from(existing.extraData ?? {});
            updatedExtra['isConsumed'] = true;
            updatedExtra['consumedAt'] = DateTime.now().toIso8601String();

            messages[idx] = existing.copyWith(
              mediaUrl: null,
              localFilePath: null,
              extraData: updatedExtra,
            );
            _chatMemoryCache[cId] = messages;
            _getChatController(cId).add(List.of(messages));
            unawaited(ChatLocalStorageService.cacheMessagesLocally(
              chatId: cId,
              messages: messages,
            ));
          }
        }
        return;
      }

      // ── Handle Delete Message ───────────────────────────────────────────
      if (event == 'delete_message' && msgId.isNotEmpty) {
        final matchingChatIds = <String>{};
        if (chatId.isNotEmpty) matchingChatIds.add(chatId);
        if (myUid.isNotEmpty && peerId.isNotEmpty) {
          matchingChatIds.add(DirectConnectionModel.getCanonicalId(myUid, peerId));
          matchingChatIds.add("${myUid}_$peerId");
          matchingChatIds.add("${peerId}_$myUid");
        }
        matchingChatIds.addAll(_chatMemoryCache.keys);
        for (final c in _connectionsCache) {
          matchingChatIds.add(c.connectionId);
        }

        for (final cId in matchingChatIds) {
          final messages = await _getOrLoadMessages(cId);
          final idx = messages.indexWhere((m) => m.id == msgId);
          if (idx >= 0) {
            messages[idx] = messages[idx].copyWith(
              isDeleted: true,
              text: "🚫 This message was deleted",
              mediaUrl: null,
            );
            _chatMemoryCache[cId] = messages;
            _getChatController(cId).add(List.of(messages));
            unawaited(ChatLocalStorageService.cacheMessagesLocally(
              chatId: cId,
              messages: messages,
            ));

            // Update connection preview if this was the last message
            await _ensureConnectionsLoaded();
            final connIdx = _connectionsCache.indexWhere((c) =>
                c.connectionId == cId ||
                DirectConnectionModel.getCanonicalId(c.user1Id, c.user2Id) == cId ||
                (peerId.isNotEmpty && c.getOtherUserId(myUid) == peerId));
            if (connIdx >= 0) {
              if (messages.isNotEmpty && messages.last.id == msgId) {
                _connectionsCache[connIdx] = _connectionsCache[connIdx].copyWith(
                  lastMessage: "🚫 This message was deleted",
                );
                await ChatLocalStorageService.cacheConnectionsLocally(_connectionsCache);
                _connectionsStreamController.add(List.of(_connectionsCache));
              }
            }
          }
        }
        return;
      }

      // ── Handle Real-Time User Profile Updated Event ─────────────────────
      if (event == 'user_profile_updated' ||
          (statusMap.containsKey('displayName') && statusMap.containsKey('userId')) ||
          (statusMap.containsKey('photoUrl') && statusMap.containsKey('userId'))) {
        final targetUserId = statusMap['userId']?.toString() ?? peerId;
        final newName = statusMap['displayName']?.toString() ?? statusMap['name']?.toString();
        final newPhoto = statusMap['photoUrl']?.toString() ?? statusMap['avatar']?.toString();

        if (targetUserId.isNotEmpty && (newName != null || newPhoto != null)) {
          await _ensureConnectionsLoaded();
          bool changed = false;

          for (int i = 0; i < _connectionsCache.length; i++) {
            final c = _connectionsCache[i];
            if (c.user1Id == targetUserId) {
              _connectionsCache[i] = c.copyWith(
                user1Name: (newName != null && newName.isNotEmpty) ? newName : c.user1Name,
                user1Photo: newPhoto ?? c.user1Photo,
              );
              changed = true;
            } else if (c.user2Id == targetUserId) {
              _connectionsCache[i] = c.copyWith(
                user2Name: (newName != null && newName.isNotEmpty) ? newName : c.user2Name,
                user2Photo: newPhoto ?? c.user2Photo,
              );
              changed = true;
            }
          }

          if (changed) {
            await ChatLocalStorageService.cacheConnectionsLocally(_connectionsCache);
            _connectionsStreamController.add(List.of(_connectionsCache));
          }

          // Update in-memory chat message sender photo/name if active
          for (final entry in _chatMemoryCache.entries) {
            bool msgChanged = false;
            final msgs = entry.value;
            for (int i = 0; i < msgs.length; i++) {
              if (msgs[i].senderId == targetUserId) {
                msgs[i] = msgs[i].copyWith(
                  senderName: (newName != null && newName.isNotEmpty) ? newName : msgs[i].senderName,
                  senderPhoto: newPhoto ?? msgs[i].senderPhoto,
                );
                msgChanged = true;
              }
            }
            if (msgChanged) {
              _getChatController(entry.key).add(List.of(msgs));
            }
          }

          onGlobalUserProfileUpdated?.call(targetUserId, newName, newPhoto);
        }
        return;
      }

      // Collect all possible key aliases for this chat connection
      final matchingChatIds = <String>{};
      if (chatId.isNotEmpty) {
        matchingChatIds.add(chatId);
        matchingChatIds.add(DirectConnectionModel.canonicalize(chatId));
      }
      if (myUid.isNotEmpty && peerId.isNotEmpty) {
        matchingChatIds.add(DirectConnectionModel.getCanonicalId(myUid, peerId));
        matchingChatIds.add("${myUid}_$peerId");
        matchingChatIds.add("${peerId}_$myUid");
      }
      if (_activeChatId != null && _activeChatId!.isNotEmpty) {
        matchingChatIds.add(_activeChatId!);
        matchingChatIds.add(DirectConnectionModel.canonicalize(_activeChatId!));
      }
      await _ensureConnectionsLoaded();
      for (final conn in _connectionsCache) {
        if ((chatId.isNotEmpty && (conn.connectionId == chatId || DirectConnectionModel.canonicalize(conn.connectionId) == DirectConnectionModel.canonicalize(chatId))) ||
            (peerId.isNotEmpty && conn.getOtherUserId(myUid) == peerId)) {
          matchingChatIds.add(conn.connectionId);
          matchingChatIds.add(DirectConnectionModel.canonicalize(conn.connectionId));
        }
      }

      if (matchingChatIds.isEmpty) return;

      for (final cId in matchingChatIds) {
        final messages = await _getOrLoadMessages(cId);
        if (messages.isEmpty) continue;

        bool changed = false;

        // ── Handle Read Receipts (Double Green Tick) ──────────────────────
        if (event == 'message_read' || statusMap['status'] == 'read') {
          final now = DateTime.now();
          for (int i = 0; i < messages.length; i++) {
            if (messages[i].senderId == myUid &&
                messages[i].status != MessageDeliveryStatus.read) {
              messages[i] = messages[i].copyWith(
                status: MessageDeliveryStatus.read,
                readAt: now,
                deliveredAt: messages[i].deliveredAt ?? now,
              );
              changed = true;
            }
          }
        }
        // ── Handle True Delivery Receipts (Double Grey Tick) ───────────────
        // Only trigger when recipient client has truly received and saved the message
        else if (statusMap['status'] == 'delivered' ||
            (event == 'message_delivered' &&
                statusMap['status'] != 'queued_offline' &&
                statusMap['status'] != 'sent')) {
          final now = DateTime.now();
          if (msgId.isNotEmpty) {
            final idx = messages.indexWhere((m) => m.id == msgId);
            if (idx >= 0 &&
                (messages[idx].status == MessageDeliveryStatus.sending ||
                    messages[idx].status == MessageDeliveryStatus.sent)) {
              messages[idx] = messages[idx].copyWith(
                status: MessageDeliveryStatus.delivered,
                deliveredAt: now,
              );
              changed = true;
            }
          } else {
            // Bulk delivered acknowledgment
            for (int i = 0; i < messages.length; i++) {
              if (messages[i].senderId == myUid &&
                  (messages[i].status == MessageDeliveryStatus.sending ||
                      messages[i].status == MessageDeliveryStatus.sent)) {
                messages[i] = messages[i].copyWith(
                  status: MessageDeliveryStatus.delivered,
                  deliveredAt: now,
                );
                changed = true;
              }
            }
          }
        }
        // ── Handle Server Sent / Offline Buffer Acknowledgments (Single Grey Tick)
        else if (event == 'message_sent' ||
            statusMap['status'] == 'sent' ||
            statusMap['status'] == 'queued_offline') {
          if (msgId.isNotEmpty) {
            final idx = messages.indexWhere((m) => m.id == msgId);
            if (idx >= 0 && messages[idx].status == MessageDeliveryStatus.sending) {
              messages[idx] = messages[idx].copyWith(status: MessageDeliveryStatus.sent);
              changed = true;
            }
          }
        }

        if (changed) {
          _chatMemoryCache[cId] = messages;
          // ⚡ 0ms Instant UI update for open chat screen
          _getChatController(cId).add(List.of(messages));
          // Async background local phone storage write
          unawaited(ChatLocalStorageService.cacheMessagesLocally(
            chatId: cId,
            messages: messages,
          ));
          // Synchronize last message and unread count in _connectionsCache so Chat List ticks reflect status immediately
          if (messages.isNotEmpty) {
            final latest = messages.last;
            final cIdx = _connectionsCache.indexWhere((c) =>
                c.connectionId == cId ||
                DirectConnectionModel.canonicalize(c.connectionId) == DirectConnectionModel.canonicalize(cId) ||
                (peerId.isNotEmpty && c.getOtherUserId(myUid) == peerId));
            if (cIdx >= 0) {
              final conn = _connectionsCache[cIdx];
              int newUnreadUser1 = conn.unreadCountUser1;
              int newUnreadUser2 = conn.unreadCountUser2;
              if (event == 'message_read' || statusMap['status'] == 'read') {
                if (conn.user1Id == myUid) {
                  newUnreadUser2 = 0;
                } else if (conn.user2Id == myUid) {
                  newUnreadUser1 = 0;
                }
              }
              final expectedLastMsgText = latest.isSticker && (latest.text.trim().isEmpty || latest.text.trim().toLowerCase() == 'sticker' || latest.text.trim() == '📷 Photo')
                  ? 'Sticker'
                  : latest.text;
              final expectedLastType = latest.isSticker ? 'sticker' : latest.type.name;
              _connectionsCache[cIdx] = conn.copyWith(
                lastMessage: expectedLastMsgText,
                lastMessageType: expectedLastType,
                lastMessageSenderId: latest.senderId,
                lastMessageTime: latest.timestamp,
                unreadCountUser1: newUnreadUser1,
                unreadCountUser2: newUnreadUser2,
              );
              unawaited(ChatLocalStorageService.cacheConnectionsLocally(_connectionsCache));
            }
          }
          // Instant update for chat list screen ticks
          _connectionsStreamController.add(List.of(_connectionsCache));
        }
      }
    });

    // Listen to real-time presence updates (Online / Offline / Last Seen)
    _presenceSub = _relay.presenceStream.listen((presenceMap) async {
      final userId = presenceMap['userId']?.toString() ?? presenceMap['senderId']?.toString() ?? '';
      if (userId.isEmpty) return;
      final isOnline = presenceMap['isOnline'] == true;
      final lastSeenRaw = presenceMap['lastSeen'];
      DateTime? lastSeen;
      if (lastSeenRaw is int && lastSeenRaw > 0) {
        lastSeen = DateTime.fromMillisecondsSinceEpoch(lastSeenRaw);
      } else if (lastSeenRaw is String && lastSeenRaw.isNotEmpty) {
        final parsedInt = int.tryParse(lastSeenRaw);
        if (parsedInt != null && parsedInt > 0) {
          lastSeen = DateTime.fromMillisecondsSinceEpoch(parsedInt);
        } else {
          lastSeen = DateTime.tryParse(lastSeenRaw);
        }
      }

      Future<void> applyPresence(bool onlineVal, DateTime? seenVal) async {
        if (_connectionsCache.isEmpty) {
          final loaded = await ChatLocalStorageService.loadLocalCachedConnections();
          _connectionsCache.addAll(loaded);
        }

        bool updated = false;
        for (int i = 0; i < _connectionsCache.length; i++) {
          final c = _connectionsCache[i];
          if (c.user1Id == userId || c.user2Id == userId) {
            _connectionsCache[i] = c.copyWithUserOnline(
              userId: userId,
              isOnline: onlineVal,
              lastSeen: seenVal,
            );
            updated = true;
          }
        }

        if (updated) {
          await ChatLocalStorageService.cacheConnectionsLocally(_connectionsCache);
          _connectionsStreamController.add(List.of(_connectionsCache));
        }
      }

      if (isOnline) {
        // User came online: cancel pending offline flap timer immediately
        _presenceOfflineTimers[userId]?.cancel();
        _presenceOfflineTimers.remove(userId);
        await applyPresence(true, lastSeen);
      } else {
        // User reported offline: apply 1000ms delay grace period to eliminate rapid on/off flickering
        _presenceOfflineTimers[userId]?.cancel();
        _presenceOfflineTimers[userId] = Timer(const Duration(milliseconds: 1000), () async {
          _presenceOfflineTimers.remove(userId);
          await applyPresence(false, lastSeen);
        });
      }
    });
  }

  /// Safely resolve current user's UID across memory, auth provider, SharedPreferences, or guest state
  Future<String> _getMyUid() async {
    String myUid = _relay.currentUser?.uid ?? '';
    if (myUid.isNotEmpty) return myUid;


    try {
      final sp = await SharedPreferences.getInstance();
      final rawUser = sp.getString('cf_auth_user_data');
      if (rawUser != null && rawUser.isNotEmpty) {
        final data = jsonDecode(rawUser) as Map<String, dynamic>;
        myUid = data['uid']?.toString() ?? '';
        if (_relay.currentUser == null && myUid.isNotEmpty) {
          final user = UserModel.fromMap(data);
          _relay.updateCurrentUser(user);
        }
        if (myUid.isNotEmpty) return myUid;
      }
      final guestUid = sp.getString('auth_guest_device_uid') ??
          sp.getString('auth_guest_uid') ??
          '';
      if (guestUid.isNotEmpty) return guestUid;
    } catch (_) {}

    return '';
  }

  /// ☁️ Sync all messages for a specific chat from Cloudflare D1
  Future<void> syncMessagesForChat(String connectionId, [String? userId]) async {
    final canon = DirectConnectionModel.canonicalize(connectionId);
    if (canon.isEmpty) return;
    final myUid = userId ?? await _getMyUid();
    try {
      final rawList = await CloudflareDbService.instance.fetchDirectMessagesCloud(
        chatId: canon,
        userId: myUid,
        limit: 100,
      );
      if (rawList.isEmpty) return;
      for (final raw in rawList) {
        final normalized = Map<String, dynamic>.from(raw);
        if (normalized['text'] == null || normalized['text'].toString().isEmpty) {
          normalized['text'] = normalized['content'] ??
              normalized['message'] ??
              normalized['encrypted_text'] ??
              normalized['encryptedText'] ??
              '';
        }
        if (normalized['timestamp'] == null) {
          normalized['timestamp'] = normalized['createdAt'] ??
              normalized['created_at'] ??
              normalized['sent_at'] ??
              normalized['sentAt'] ??
              DateTime.now().millisecondsSinceEpoch;
        }
        if (normalized['chatId'] == null || normalized['chatId'].toString().isEmpty) {
          normalized['chatId'] = canon;
        }
        if (normalized['receiverId'] == null || normalized['receiverId'].toString().isEmpty) {
          normalized['receiverId'] = normalized['recipient_id'] ??
              normalized['receiver_id'] ??
              normalized['recipientId'] ??
              myUid;
        }
        final msgId = normalized['id']?.toString() ?? '';
        final msg = DirectChatMessageModel.fromMap(normalized, msgId);
        await _handleIncomingMessage(msg, isOfflineSync: true);
      }
    } catch (e) {
      debugPrint("syncMessagesForChat error: $e");
    }
  }

  /// Public method to process incoming message from FCM / Background notifications
  Future<void> handleExternalIncomingMessage(DirectChatMessageModel msg) =>
      _handleIncomingMessage(msg, isOfflineSync: true, suppressNotification: true);

  Future<void> _handleIncomingMessage(
    DirectChatMessageModel msg, {
    bool isOfflineSync = false,
    bool suppressNotification = false,
  }) async {
    final rawChatId = msg.chatId;
    var chatId = msg.chatId;
    String myUid = await _getMyUid();
    if (myUid.isEmpty && msg.receiverId.isNotEmpty) {
      myUid = msg.receiverId;
    }

    if (myUid.isEmpty) {
      debugPrint("🚫 Ignored incoming message: No authenticated user could be resolved.");
      return;
    }

    if (msg.receiverId.isNotEmpty && msg.receiverId != myUid) {
      debugPrint("🚫 Ignored incoming message: Targeted to ${msg.receiverId} but active user is $myUid.");
      return;
    }

    if (msg.receiverId.isEmpty && msg.senderId != myUid) {
      msg = msg.copyWith(receiverId: myUid);
    }

    final isFromOther = msg.senderId != myUid;

    // CANONICAL ID: When senderId and receiverId are present and distinct, ALWAYS compute canonical ID!
    if (msg.senderId.isNotEmpty && msg.receiverId.isNotEmpty && msg.senderId != msg.receiverId) {
      chatId = DirectConnectionModel.getCanonicalId(msg.senderId, msg.receiverId);
    } else if (chatId.isNotEmpty) {
      chatId = DirectConnectionModel.canonicalize(chatId);
    }
    if (chatId.isEmpty && msg.senderId.isNotEmpty) {
      chatId = DirectConnectionModel.getCanonicalId(msg.senderId, myUid);
    }

    // If sender is blocked by current user, ignore/drop message completely
    if (isFromOther && myUid.isNotEmpty) {
      await _ensureConnectionsLoaded();
      final isBlocked = _connectionsCache.any((c) =>
          (c.connectionId == chatId || c.getOtherUserId(myUid) == msg.senderId) &&
          c.isBlockedByMe(myUid));
      if (isBlocked) {
        debugPrint("🚫 Ignored message from blocked contact: ${msg.senderId}");
        return;
      }
    }

    // Check if the user is currently inside this chat screen (or viewing latest messages)
    final isInsideChat = isInsideChatScreen(chatId, msg.senderId);
    final isViewing = isCurrentlyViewingChat(chatId, msg.senderId);

    // Decrypt ciphertext for local phone display with fallback key if rawChatId was different
    final decryptedText = ChatEncryptionService.decryptText(
      msg.text,
      chatId,
      rawChatId.isNotEmpty && rawChatId != chatId ? rawChatId : null,
    );
    final displayMsg = msg.copyWith(
      chatId: chatId,
      text: decryptedText,
      status: (isFromOther && isViewing)
          ? MessageDeliveryStatus.read
          : msg.status,
    );

    // 1. Update in-memory chat messages
    final currentList = await _getOrLoadMessages(chatId);
    final existingIdx = currentList.indexWhere((m) => m.id == displayMsg.id);
    if (existingIdx < 0) {
      currentList.add(displayMsg);
      _chatMemoryCache[chatId] = currentList;

      // 2. ⚡ 0ms Instant UI Notification across all matching streams/controllers
      _getChatController(chatId).add(List.of(currentList));
      if (rawChatId.isNotEmpty && rawChatId != chatId) {
        _chatMemoryCache[rawChatId] = currentList;
        _getChatController(rawChatId).add(List.of(currentList));
      }
      if (_activeChatId != null && _activeChatId!.isNotEmpty && _activeChatId != chatId && _activeChatId != rawChatId) {
        if (isViewing ||
            (msg.senderId.isNotEmpty && _activeChatId == DirectConnectionModel.getCanonicalId(myUid, msg.senderId))) {
          _chatMemoryCache[_activeChatId!] = currentList;
          _getChatController(_activeChatId!).add(List.of(currentList));
        }
      }

      // 3. Save permanently to local phone storage in background
      await ChatLocalStorageService.cacheMessagesLocally(
        chatId: chatId,
        messages: currentList,
      );
      if (rawChatId.isNotEmpty && rawChatId != chatId) {
        await ChatLocalStorageService.cacheMessagesLocally(
          chatId: rawChatId,
          messages: currentList,
        );
      }
    } else {
      // If message already existed but was deleted by sender while peer was offline/syncing
      if (displayMsg.isDeleted && !currentList[existingIdx].isDeleted) {
        currentList[existingIdx] = currentList[existingIdx].copyWith(
          isDeleted: true,
          text: "🚫 This message was deleted",
          mediaUrl: null,
        );
        _chatMemoryCache[chatId] = currentList;
        _getChatController(chatId).add(List.of(currentList));
        if (rawChatId.isNotEmpty && rawChatId != chatId) {
          _chatMemoryCache[rawChatId] = currentList;
          _getChatController(rawChatId).add(List.of(currentList));
        }
        unawaited(ChatLocalStorageService.cacheMessagesLocally(
          chatId: chatId,
          messages: currentList,
        ));
      } else if (currentList[existingIdx].text.isEmpty && displayMsg.text.isNotEmpty) {
        // If message already existed but had empty text, update it with fresh text & status
        currentList[existingIdx] = displayMsg;
        _chatMemoryCache[chatId] = currentList;
        _getChatController(chatId).add(List.of(currentList));
        if (rawChatId.isNotEmpty && rawChatId != chatId) {
          _chatMemoryCache[rawChatId] = currentList;
          _getChatController(rawChatId).add(List.of(currentList));
        }
        await ChatLocalStorageService.cacheMessagesLocally(
          chatId: chatId,
          messages: currentList,
        );
      } else if (displayMsg.status.index > currentList[existingIdx].status.index) {
        currentList[existingIdx] = currentList[existingIdx].copyWith(
          status: displayMsg.status,
          deliveredAt: displayMsg.deliveredAt ?? currentList[existingIdx].deliveredAt,
          readAt: displayMsg.readAt ?? currentList[existingIdx].readAt,
        );
        _chatMemoryCache[chatId] = currentList;
        _getChatController(chatId).add(List.of(currentList));
        await ChatLocalStorageService.cacheMessagesLocally(
          chatId: chatId,
          messages: currentList,
        );
      }
    }

    // 4. Send delivery receipt and (if actively viewed) read receipt back to sender over Go WebSocket & Cloudflare D1
    if (isFromOther) {
      _relay.sendMessageStatus('message_delivered', {
        'id': msg.id,
        'chatId': chatId,
        'connectionId': chatId,
        'status': 'delivered',
      }, targetId: msg.senderId);

      unawaited(CloudflareDbService.instance.markMessagesDelivered([msg.id]));

      if (isViewing) {
        _relay.sendMessageStatus('message_read', {
          'id': msg.id,
          'chatId': chatId,
          'connectionId': chatId,
          'readBy': myUid,
          'status': 'read',
        }, targetId: msg.senderId);
        unawaited(CloudflareDbService.instance.markMessagesRead(
          [msg.id],
          chatId: chatId,
          readBy: myUid,
        ));
      }
    }

    // 5. Trigger notification ONLY when user is outside this chat screen
    // Triggered for real-time messages and recent offline catchup syncs (deduplicated by messageId)
    final msgAgeMin = DateTime.now().difference(msg.createdAt).inMinutes;
    final isEligibleSync = !isOfflineSync || msgAgeMin < 60;
    if (isFromOther && !isInsideChat && isEligibleSync && !suppressNotification) {
      final senderName = msg.senderName.isNotEmpty ? msg.senderName : 'Friend';
      var displayBody = displayMsg.text.isNotEmpty ? displayMsg.text : '';
      if (displayBody.isEmpty) {
        switch (msg.type) {
          case DirectMessageType.image:
            displayBody = msg.isSticker ? 'Sticker' : '📷 Photo';
            break;
          case DirectMessageType.video:
            displayBody = '🎥 Video';
            break;
          case DirectMessageType.audio:
            displayBody = '🎤 Audio';
            break;
          case DirectMessageType.linkShare:
            displayBody = '🔗 Link';
            break;
          case DirectMessageType.watchPartyInvite:
            displayBody = '🍿 Watch Party';
            break;
          case DirectMessageType.callLog:
            displayBody = '📞 Call';
            break;
          case DirectMessageType.location:
            displayBody = '📍 Location';
            break;
          default:
            displayBody = 'Sent a message';
        }
      }
      unawaited(AppNotificationService.showMessageNotification(
        connectionId: chatId,
        messageId: msg.id,
        senderName: senderName,
        messageText: displayBody,
        senderId: msg.senderId,
        senderPhoto: msg.senderPhoto,
        originalTimestamp: msg.createdAt,
      ));
    } else if (isInsideChat) {
      unawaited(AppNotificationService.clearChatNotification(chatId));
      if (isFromOther && !isOfflineSync) {
        unawaited(AppSoundService.playInChatMessageSound());
      }
    }

    // Calculate exact unread count from the current message list
    final actualUnread = isViewing
        ? 0
        : currentList
            .where((m) =>
                m.senderId != myUid &&
                m.status != MessageDeliveryStatus.read &&
                !m.isDeleted)
            .length;

    // 6. Update connection preview, unread counts, and ensure connection exists in conversation list
    await _updateConnectionWithLastMessage(
      chatId,
      displayMsg,
      explicitUnreadCount: actualUnread,
    );
  }

  /// ☁️ Backup User Connections to Cloud Database (Permanent cloud persistence)
  Future<void> _backupConnectionsToCloud(String userId) async {
    if (userId.isEmpty) return;
    try {
      final jsonStr = jsonEncode(_connectionsCache.map((c) => c.toMap()).toList());
      await CloudflareDbService.instance.saveUserConnectionsCloud(userId, jsonStr);
      await CloudflareDbService.instance.saveAppSetting("user_connections_$userId", jsonStr);
    } catch (e) {
      debugPrint("Backup connections to cloud error: $e");
    }
  }

  /// ☁️ Sync User Connections from Cloud Database (Restores friends list even after phone reset/reinstall)
  Future<void> syncConnectionsWithCloud(String userId) async {
    if (userId.isEmpty) return;
    try {
      List<dynamic> list = await CloudflareDbService.instance.fetchUserConnectionsCloud(userId);
      if (list.isEmpty) {
        final settings = await CloudflareDbService.instance.getAppSettings();
        final cloudJson = settings["user_connections_$userId"];
        if (cloudJson != null && cloudJson.isNotEmpty && cloudJson != "[]") {
          list = jsonDecode(cloudJson);
        }
      }

      if (list.isNotEmpty) {
        final cloudConns = list
            .map((item) => DirectConnectionModel.fromMap(
                  Map<String, dynamic>.from(item),
                  item['connectionId'] ?? '',
                ))
            .toList();

        await _ensureConnectionsLoaded();

        final Map<String, DirectConnectionModel> merged = {};
        // 1. Seed with cloud connections
        for (final c in cloudConns) {
          final key = DirectConnectionModel.getCanonicalId(c.user1Id, c.user2Id);
          merged[key] = c;
        }
        // 2. Merge local connections with latest activity and preserve read state
        for (final c in _connectionsCache) {
          final key = DirectConnectionModel.getCanonicalId(c.user1Id, c.user2Id);
          if (!merged.containsKey(key)) {
            merged[key] = c;
          } else {
            final existing = merged[key]!;
            final isChatActive = _activeChatId != null &&
                (_activeChatId == c.connectionId || _activeChatId == key);

            // If chat is active or either local/existing unread is 0, systematically keep 0 unread!
            final unread1 = (c.unreadCountUser1 == 0 || existing.unreadCountUser1 == 0 || (isChatActive && c.user1Id == userId))
                ? 0
                : (c.lastMessageTime.isAfter(existing.lastMessageTime) ? c.unreadCountUser1 : existing.unreadCountUser1);
            final unread2 = (c.unreadCountUser2 == 0 || existing.unreadCountUser2 == 0 || (isChatActive && c.user2Id == userId))
                ? 0
                : (c.lastMessageTime.isAfter(existing.lastMessageTime) ? c.unreadCountUser2 : existing.unreadCountUser2);

            final useLocalMsg = c.lastMessageTime.isAfter(existing.lastMessageTime) || c.lastMessageTime.isAtSameMomentAs(existing.lastMessageTime);

            // Merge names and photos
            String u1Name = c.user1Name.isNotEmpty && c.user1Name != 'Friend' && c.user1Name != 'Me' ? c.user1Name : existing.user1Name;
            String u1Photo = c.user1Photo.isNotEmpty ? c.user1Photo : existing.user1Photo;
            String u2Name = c.user2Name.isNotEmpty && c.user2Name != 'Friend' && c.user2Name != 'Me' ? c.user2Name : existing.user2Name;
            String u2Photo = c.user2Photo.isNotEmpty ? c.user2Photo : existing.user2Photo;

            merged[key] = existing.copyWith(
              user1Name: u1Name,
              user1Photo: u1Photo,
              user2Name: u2Name,
              user2Photo: u2Photo,
              status: (c.isConnected && !existing.isConnected) ? c.status : existing.status,
              lastMessage: useLocalMsg ? c.lastMessage : existing.lastMessage,
              lastMessageType: useLocalMsg ? c.lastMessageType : existing.lastMessageType,
              lastMessageSenderId: useLocalMsg ? c.lastMessageSenderId : existing.lastMessageSenderId,
              lastMessageTime: useLocalMsg ? c.lastMessageTime : existing.lastMessageTime,
              unreadCountUser1: unread1,
              unreadCountUser2: unread2,
              user1Typing: false,
              user2Typing: false,
            );
          }
        }

        final result = merged.values.toList();
        result.sort((a, b) => b.lastMessageTime.compareTo(a.lastMessageTime));
        _connectionsCache.clear();
        _connectionsCache.addAll(result);

        await ChatLocalStorageService.cacheConnectionsLocally(_connectionsCache);
        _connectionsStreamController.add(List.of(_connectionsCache));
      }
    } catch (e) {
      debugPrint("Sync connections with cloud error: $e");
    }
  }

  /// ☁️ Sync all pending undelivered messages from Cloudflare D1 (Ensures 0 message loss when app is closed)
  Future<void> syncPendingMessagesFromCloud([String? userId]) async {
    final uid = userId ?? _relay.currentUser?.uid;
    if (uid == null || uid.isEmpty) return;
    try {
      final rawList = await CloudflareDbService.instance.fetchPendingMessages(uid);
      if (rawList.isEmpty) return;
      debugPrint("📥 [Cloud Sync]: Fetched ${rawList.length} pending offline messages from Cloudflare D1");
      for (final raw in rawList) {
        // Normalize raw D1 map: the Cloudflare Worker / D1 schema may use different
        // column names than our Dart model expects. We remap known aliases here so that
        // fromMap always receives a consistent map regardless of backend column naming.
        final normalized = Map<String, dynamic>.from(raw);

        // 1. Ensure 'text' field is set (D1 may store message body as 'content' or 'message')
        if ((normalized['text'] == null || normalized['text'].toString().isEmpty)) {
          normalized['text'] = normalized['content'] ??
              normalized['message'] ??
              normalized['encrypted_text'] ??
              normalized['encryptedText'] ??
              '';
        }

        // 2. Ensure 'timestamp' is set — D1 may return 'created_at', 'sent_at', or 'createdAt'
        if (normalized['timestamp'] == null) {
          normalized['timestamp'] = normalized['createdAt'] ??
              normalized['created_at'] ??
              normalized['sent_at'] ??
              normalized['sentAt'] ??
              DateTime.now().millisecondsSinceEpoch;
        }

        // 3. Ensure 'chatId' is set — reconstruct canonical ID from sender+receiver if missing
        if (normalized['chatId'] == null || normalized['chatId'].toString().isEmpty) {
          normalized['chatId'] = normalized['chat_id'] ??
              normalized['connectionId'] ??
              normalized['connection_id'] ?? '';
        }
        if (normalized['chatId'] == null || normalized['chatId'].toString().isEmpty) {
          final senderId = normalized['senderId']?.toString() ??
              normalized['sender_id']?.toString() ?? '';
          final receiverId = normalized['receiverId']?.toString() ??
              normalized['recipient_id']?.toString() ??
              normalized['receiver_id']?.toString() ?? '';
          if (senderId.isNotEmpty && receiverId.isNotEmpty) {
            normalized['chatId'] =
                DirectConnectionModel.getCanonicalId(senderId, receiverId);
          }
        }

        // 4. Map 'receiverId' aliases
        if (normalized['receiverId'] == null || normalized['receiverId'].toString().isEmpty) {
          normalized['receiverId'] = normalized['recipient_id'] ??
              normalized['receiver_id'] ??
              normalized['recipientId'] ?? '';
        }

        // 5. Map 'mediaUrl' and 'type' aliases
        if (normalized['mediaUrl'] == null || normalized['mediaUrl'].toString().isEmpty) {
          normalized['mediaUrl'] = normalized['media_url'] ?? normalized['url'] ?? '';
        }
        if (normalized['type'] == null || normalized['type'].toString().isEmpty) {
          normalized['type'] = normalized['messageType'] ?? normalized['message_type'] ?? 'text';
        }

        final msgId = normalized['id']?.toString() ?? '';
        final msg = DirectChatMessageModel.fromMap(
            normalized, msgId);
        await _handleIncomingMessage(msg, isOfflineSync: true);
      }

      // Explicitly mark all retrieved messages as delivered in Cloudflare D1
      final idsToMark = rawList
          .map((r) => r['id']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toList();
      if (idsToMark.isNotEmpty) {
        unawaited(CloudflareDbService.instance.markMessagesDelivered(idsToMark));
      }
    } catch (e) {
      debugPrint("syncPendingMessagesFromCloud error: $e");
    }
  }

  /// ☁️ Sync Real-Time Delivery / Read / Deletion Statuses of Messages from Cloudflare D1
  /// (Converts single tick -> double tick and reconciles offline 'delete for everyone' actions)
  Future<void> syncPendingMessageStatuses({String? specificChatId}) async {
    final targetChatId = specificChatId ?? _activeChatId;
    if (targetChatId == null || targetChatId.isEmpty) return;
    final myUid = _relay.currentUser?.uid ?? '';
    if (myUid.isEmpty) return;

    try {
      final messages = await _getOrLoadMessages(targetChatId);
      final now = DateTime.now();

      // Query sent messages needing delivery/read ticks AND any received message within 48h to detect delete for everyone
      final idsToCheck = messages
          .where((m) =>
              (m.senderId == myUid &&
                  (m.status == MessageDeliveryStatus.sending ||
                      m.status == MessageDeliveryStatus.sent ||
                      m.status == MessageDeliveryStatus.delivered)) ||
              (!m.isDeleted &&
                  now.difference(m.timestamp) <= deleteForEveryoneLimit))
          .map((m) => m.id)
          .where((id) => id.isNotEmpty)
          .take(100)
          .toList();

      if (idsToCheck.isEmpty) return;

      final statuses =
          await CloudflareDbService.instance.fetchMessageStatuses(idsToCheck);
      if (statuses.isEmpty) return;

      bool changed = false;
      for (int i = 0; i < messages.length; i++) {
        final mId = messages[i].id;
        if (statuses.containsKey(mId)) {
          final st = statuses[mId]!;
          if (st == 'deleted') {
            if (!messages[i].isDeleted) {
              messages[i] = messages[i].copyWith(
                isDeleted: true,
                text: "🚫 This message was deleted",
                mediaUrl: null,
              );
              changed = true;
            }
          } else if (messages[i].senderId == myUid) {
            if (st == 'delivered' &&
                messages[i].status != MessageDeliveryStatus.delivered &&
                messages[i].status != MessageDeliveryStatus.read) {
              messages[i] = messages[i].copyWith(
                status: MessageDeliveryStatus.delivered,
                deliveredAt: messages[i].deliveredAt ?? now,
              );
              changed = true;
            } else if (st == 'read' &&
                messages[i].status != MessageDeliveryStatus.read) {
              messages[i] = messages[i].copyWith(
                status: MessageDeliveryStatus.read,
                readAt: messages[i].readAt ?? now,
                deliveredAt: messages[i].deliveredAt ?? now,
              );
              changed = true;
            }
          }
        }
      }

      if (changed) {
        _chatMemoryCache[targetChatId] = messages;
        _getChatController(targetChatId).add(List.of(messages));
        await ChatLocalStorageService.cacheMessagesLocally(
          chatId: targetChatId,
          messages: messages,
        );
        // Refresh connection list ticks
        await _ensureConnectionsLoaded();
        if (messages.isNotEmpty) {
          final cIdx = _connectionsCache.indexWhere((c) =>
              c.connectionId == targetChatId ||
              DirectConnectionModel.canonicalize(c.connectionId) == DirectConnectionModel.canonicalize(targetChatId));
          if (cIdx >= 0) {
            final conn = _connectionsCache[cIdx];
            final latest = messages.last;
            int newUnreadUser1 = conn.unreadCountUser1;
            int newUnreadUser2 = conn.unreadCountUser2;
            final isFullyRead = !messages.any((m) => m.senderId == myUid && m.status != MessageDeliveryStatus.read);
            if (isFullyRead) {
              if (conn.user1Id == myUid) newUnreadUser2 = 0;
              if (conn.user2Id == myUid) newUnreadUser1 = 0;
            }
            final expectedLastMsgText = latest.isSticker && (latest.text.trim().isEmpty || latest.text.trim().toLowerCase() == 'sticker' || latest.text.trim() == '📷 Photo')
                ? 'Sticker'
                : latest.text;
            final expectedLastType = latest.isSticker ? 'sticker' : latest.type.name;
            _connectionsCache[cIdx] = conn.copyWith(
              lastMessage: expectedLastMsgText,
              lastMessageType: expectedLastType,
              lastMessageSenderId: latest.senderId,
              lastMessageTime: latest.timestamp,
              unreadCountUser1: newUnreadUser1,
              unreadCountUser2: newUnreadUser2,
            );
            unawaited(ChatLocalStorageService.cacheConnectionsLocally(_connectionsCache));
          }
        }
        _connectionsStreamController.add(List.of(_connectionsCache));
      }
    } catch (e) {
      debugPrint("syncPendingMessageStatuses error: $e");
    }
  }

  bool _connectionsLoaded = false;

  Future<void> _ensureConnectionsLoaded() async {
    if (_connectionsLoaded) return;
    final loaded = await ChatLocalStorageService.loadLocalCachedConnections();
    _connectionsCache.clear();
    // Presence & Typing are ephemeral — always start clean & offline upon loading from disk!
    _connectionsCache.addAll(
      loaded.map((c) => c.copyWith(
        user1Online: false,
        user2Online: false,
        user1Typing: false,
        user2Typing: false,
      )).toList(),
    );

    // Reconcile connection lastMessage and unreadCount with ground truth messages on disk/in memory
    String myUid = _relay.currentUser?.uid ?? '';
    if (myUid.isEmpty) {
      myUid = await _getMyUid();
    }
    bool anyReconciled = false;
    for (int i = 0; i < _connectionsCache.length; i++) {
      var conn = _connectionsCache[i];
      final canon = (conn.user1Id.isNotEmpty && conn.user2Id.isNotEmpty)
          ? DirectConnectionModel.getCanonicalId(conn.user1Id, conn.user2Id)
          : DirectConnectionModel.canonicalize(conn.connectionId);
      var msgs = await ChatLocalStorageService.loadLocalCachedMessages(conn.connectionId);
      if (msgs.isEmpty && canon.isNotEmpty && canon != conn.connectionId) {
        msgs = await ChatLocalStorageService.loadLocalCachedMessages(canon);
      }
      if (msgs.isNotEmpty) {
        final lastMsg = msgs.last;
        bool changed = false;
        final expectedLastMsgText = lastMsg.isSticker && (lastMsg.text.trim().isEmpty || lastMsg.text.trim().toLowerCase() == 'sticker' || lastMsg.text.trim() == '📷 Photo')
            ? 'Sticker'
            : lastMsg.text;
        final expectedLastType = lastMsg.isSticker ? 'sticker' : lastMsg.type.name;
        if (conn.lastMessage != expectedLastMsgText || conn.lastMessageType != expectedLastType || conn.lastMessageSenderId != lastMsg.senderId) {
          conn = conn.copyWith(
            lastMessage: expectedLastMsgText,
            lastMessageType: expectedLastType,
            lastMessageSenderId: lastMsg.senderId,
            lastMessageTime: lastMsg.timestamp,
          );
          changed = true;
        }
        if (myUid.isNotEmpty) {
          final trueUnread = msgs.where((m) => m.senderId != myUid && m.status != MessageDeliveryStatus.read && !m.isDeleted).length;
          if (myUid == conn.user1Id && conn.unreadCountUser1 != trueUnread) {
            conn = conn.copyWith(unreadCountUser1: trueUnread);
            changed = true;
          } else if (myUid == conn.user2Id && conn.unreadCountUser2 != trueUnread) {
            conn = conn.copyWith(unreadCountUser2: trueUnread);
            changed = true;
          }
        }
        if (changed) {
          _connectionsCache[i] = conn;
          anyReconciled = true;
        }
      } else {
        // If there are 0 messages inside the chat, connection MUST NOT show a stale preview message or unread count
        if (conn.lastMessage.isNotEmpty || conn.unreadCountUser1 > 0 || conn.unreadCountUser2 > 0) {
          _connectionsCache[i] = conn.copyWith(
            lastMessage: '',
            lastMessageType: 'text',
            unreadCountUser1: 0,
            unreadCountUser2: 0,
          );
          anyReconciled = true;
        }
      }
    }
    if (anyReconciled) {
      unawaited(ChatLocalStorageService.cacheConnectionsLocally(_connectionsCache));
    }
    await _reconcileAndHealStoredData();
    _connectionsLoaded = true;
  }

  /// 🔄 Automatically reconcile and migrate any misplaced/orphan messages into their canonical conversation files
  Future<void> _reconcileAndHealStoredData() async {
    final myUid = _relay.currentUser?.uid ?? '';

    try {
      // 1. Remove invalid self-connections
      final toRemove = <int>[];
      for (int i = 0; i < _connectionsCache.length; i++) {
        final c = _connectionsCache[i];
        if (c.user1Id.isNotEmpty && c.user1Id == c.user2Id) {
          toRemove.add(i);
        }
      }
      for (final idx in toRemove.reversed) {
        final badConn = _connectionsCache.removeAt(idx);
        debugPrint("🧹 Purged invalid self-connection: ${badConn.connectionId}");
      }

      // 2. Discover misplaced / duplicate message caches on disk and merge into canonical files
      final candidateKeys = <String>{};
      if (myUid.isNotEmpty) {
        candidateKeys.add("${myUid}_$myUid");
      }
      for (final c in _connectionsCache) {
        if (myUid.isNotEmpty) {
          final other = c.getOtherUserId(myUid);
          if (other.isNotEmpty && other != myUid) {
            candidateKeys.add("${other}_$other");
            candidateKeys.add("${other}_$myUid");
          }
        }
      }

      for (final badKey in candidateKeys) {
        final orphanMsgs = await ChatLocalStorageService.loadLocalCachedMessages(badKey);
        if (orphanMsgs.isNotEmpty) {
          debugPrint("🔄 Found ${orphanMsgs.length} messages in orphan/corrupt cache '$badKey'. Migrating...");
          final grouped = <String, List<DirectChatMessageModel>>{};
          for (final msg in orphanMsgs) {
            final s = msg.senderId;
            final r = msg.receiverId;
            if (s.isNotEmpty && r.isNotEmpty && s != r) {
              final canonId = DirectConnectionModel.getCanonicalId(s, r);
              grouped.putIfAbsent(canonId, () => []).add(msg.copyWith(chatId: canonId));
            }
          }

          for (final entry in grouped.entries) {
            final canonId = entry.key;
            final msgsToMerge = entry.value;
            final targetMsgs = await _getOrLoadMessages(canonId);
            final msgMap = <String, DirectChatMessageModel>{};
            for (final m in targetMsgs) {
              msgMap[m.id] = m;
            }
            for (final m in msgsToMerge) {
              msgMap[m.id] = m;
            }
            final merged = msgMap.values.toList();
            merged.sort((a, b) => a.timestamp.compareTo(b.timestamp));
            _chatMemoryCache[canonId] = merged;
            if (_chatStreamControllers.containsKey(canonId)) {
              _chatStreamControllers[canonId]!.add(List.of(merged));
            }
            await ChatLocalStorageService.cacheMessagesLocally(
              chatId: canonId,
              messages: merged,
            );
            debugPrint("✅ Successfully migrated ${msgsToMerge.length} messages into $canonId!");
          }
        }
      }

      if (toRemove.isNotEmpty) {
        await ChatLocalStorageService.cacheConnectionsLocally(_connectionsCache);
        _connectionsStreamController.add(List.of(_connectionsCache));
        if (myUid.isNotEmpty) {
          unawaited(_backupConnectionsToCloud(myUid));
        }
      }
    } catch (e) {
      debugPrint("Error in _reconcileAndHealStoredData: $e");
    }
  }

  Future<void> _updateConnectionWithLastMessage(
      String connectionId, DirectChatMessageModel msg, {int? explicitUnreadCount}) async {
    await _ensureConnectionsLoaded();

    final myUid = _relay.currentUser?.uid ?? '';
    final canonicalId = (msg.senderId.isNotEmpty && msg.receiverId.isNotEmpty && msg.senderId != msg.receiverId)
        ? DirectConnectionModel.getCanonicalId(msg.senderId, msg.receiverId)
        : DirectConnectionModel.canonicalize(connectionId.isNotEmpty ? connectionId : msg.chatId);

    final idx = _connectionsCache.indexWhere((c) {
      if (c.connectionId == canonicalId || c.connectionId == connectionId) return true;
      final otherId = c.getOtherUserId(myUid);
      return (msg.senderId == otherId || msg.receiverId == otherId);
    });

    final isFromOther = msg.senderId != myUid;

    String newStatus = 'connected';
    String newRequestedBy = '';

    if (msg.type == DirectMessageType.connectionRequest) {
      newStatus = 'pending';
      newRequestedBy = msg.senderId;
    } else if (msg.type == DirectMessageType.connectionAccepted) {
      newStatus = 'connected';
    }

    if (idx >= 0) {
      final oldConn = _connectionsCache[idx];
      final isUser1 = oldConn.user1Id == myUid;
      final statusToUse = (oldConn.status == 'connected' && newStatus == 'pending')
          ? 'connected'
          : (newStatus != 'connected' || msg.type == DirectMessageType.connectionAccepted ? newStatus : oldConn.status);

      final isChatActiveAndViewing = isCurrentlyViewingChat(connectionId, msg.senderId) ||
          isCurrentlyViewingChat(oldConn.connectionId, msg.senderId) ||
          isCurrentlyViewingChat(canonicalId, msg.senderId);

      final shouldIncrementUnread = isFromOther && !isChatActiveAndViewing;

      // Dynamically update usernames and photos from sender info or current profile
      String u1Name = oldConn.user1Name;
      String u1Photo = oldConn.user1Photo;
      String u2Name = oldConn.user2Name;
      String u2Photo = oldConn.user2Photo;

      final currentDisplayName = _relay.currentUser?.displayName;
      final currentPhotoUrl = _relay.currentUser?.photoUrl;

      // Sync current user's profile info if available
      if (myUid.isNotEmpty) {
        if (oldConn.user1Id == myUid) {
          if (currentDisplayName != null && currentDisplayName.isNotEmpty && currentDisplayName != 'Me') {
            u1Name = currentDisplayName;
          }
          if (currentPhotoUrl != null && currentPhotoUrl.isNotEmpty) {
            u1Photo = currentPhotoUrl;
          }
        } else if (oldConn.user2Id == myUid) {
          if (currentDisplayName != null && currentDisplayName.isNotEmpty && currentDisplayName != 'Me') {
            u2Name = currentDisplayName;
          }
          if (currentPhotoUrl != null && currentPhotoUrl.isNotEmpty) {
            u2Photo = currentPhotoUrl;
          }
        }
      }

      // Sync peer's profile info from incoming wire message
      if (msg.senderId.isNotEmpty && msg.senderName.isNotEmpty && msg.senderName != 'Friend') {
        if (oldConn.user1Id == msg.senderId) {
          u1Name = msg.senderName;
          if (msg.senderPhoto.isNotEmpty) u1Photo = msg.senderPhoto;
        } else if (oldConn.user2Id == msg.senderId) {
          u2Name = msg.senderName;
          if (msg.senderPhoto.isNotEmpty) u2Photo = msg.senderPhoto;
        }
      }

      final msgsForCount = _chatMemoryCache[canonicalId] ?? _chatMemoryCache[connectionId];
      final updated = oldConn.copyWith(
        user1Name: u1Name,
        user1Photo: u1Photo,
        user2Name: u2Name,
        user2Photo: u2Photo,
        status: statusToUse,
        requestedBy: newRequestedBy.isNotEmpty ? newRequestedBy : oldConn.requestedBy,
        lastMessage: msg.isSticker && (msg.text.trim().isEmpty || msg.text.trim().toLowerCase() == 'sticker' || msg.text.trim() == '📷 Photo')
            ? 'Sticker'
            : msg.text,
        lastMessageType: msg.isSticker ? 'sticker' : msg.type.name,
        lastMessageSenderId: msg.senderId,
        lastMessageTime: msg.createdAt,
        unreadCountUser1: isChatActiveAndViewing
            ? (isUser1 ? 0 : oldConn.unreadCountUser1)
            : (explicitUnreadCount != null && isUser1
                ? explicitUnreadCount
                : (shouldIncrementUnread && isUser1
                    ? (msgsForCount != null
                        ? msgsForCount.where((m) => m.senderId != myUid && m.status != MessageDeliveryStatus.read && !m.isDeleted).length
                        : oldConn.unreadCountUser1 + 1)
                    : oldConn.unreadCountUser1)),
        unreadCountUser2: isChatActiveAndViewing
            ? (!isUser1 ? 0 : oldConn.unreadCountUser2)
            : (explicitUnreadCount != null && !isUser1
                ? explicitUnreadCount
                : (shouldIncrementUnread && !isUser1
                    ? (msgsForCount != null
                        ? msgsForCount.where((m) => m.senderId != myUid && m.status != MessageDeliveryStatus.read && !m.isDeleted).length
                        : oldConn.unreadCountUser2 + 1)
                    : oldConn.unreadCountUser2)),
      );
      _connectionsCache[idx] = updated;
      _connectionsCache.sort(
          (a, b) => b.lastMessageTime.compareTo(a.lastMessageTime));
      _connectionsStreamController.add(List.of(_connectionsCache));
      unawaited(ChatLocalStorageService.cacheConnectionsLocally(_connectionsCache));
      if (myUid.isNotEmpty) {
        unawaited(_backupConnectionsToCloud(myUid));
      }
    } else {
      // Create new single connection
      final otherName = isFromOther ? (msg.senderName.isNotEmpty ? msg.senderName : 'Friend') : 'Friend';
      final otherPhoto = isFromOther ? msg.senderPhoto : '';
      final otherUid = isFromOther ? msg.senderId : msg.receiverId;

      if (otherUid.isEmpty || otherUid == myUid) {
        debugPrint("🚫 [direct_chat] Prevented creating self-connection for uid: $myUid");
        return;
      }

      final isUser1 = myUid.compareTo(otherUid) < 0;

      final newConn = DirectConnectionModel(
        connectionId: canonicalId,
        user1Id: isUser1 ? myUid : otherUid,
        user1Name: isUser1 ? (_relay.currentUser?.displayName ?? 'Me') : otherName,
        user1Photo: isUser1 ? (_relay.currentUser?.photoUrl ?? '') : otherPhoto,
        user2Id: isUser1 ? otherUid : myUid,
        user2Name: isUser1 ? otherName : (_relay.currentUser?.displayName ?? 'Me'),
        user2Photo: isUser1 ? otherPhoto : (_relay.currentUser?.photoUrl ?? ''),
        status: newStatus,
        requestedBy: newRequestedBy.isNotEmpty ? newRequestedBy : msg.senderId,
        lastMessage: msg.isSticker && (msg.text.trim().isEmpty || msg.text.trim().toLowerCase() == 'sticker' || msg.text.trim() == '📷 Photo')
            ? 'Sticker'
            : msg.text,
        lastMessageType: msg.isSticker ? 'sticker' : msg.type.name,
        lastMessageSenderId: msg.senderId,
        lastMessageTime: msg.createdAt,
        unreadCountUser1: (isFromOther && isUser1) ? (explicitUnreadCount ?? 1) : 0,
        unreadCountUser2: (isFromOther && !isUser1) ? (explicitUnreadCount ?? 1) : 0,
        createdAt: DateTime.now(),
        disappearingTimerHours: 0,
      );
      _connectionsCache.insert(0, newConn);
      _connectionsStreamController.add(List.of(_connectionsCache));
      unawaited(ChatLocalStorageService.cacheConnectionsLocally(_connectionsCache));
      if (myUid.isNotEmpty) {
        unawaited(_backupConnectionsToCloud(myUid));
      }
    }
  }

  StreamController<List<DirectChatMessageModel>> _getChatController(
      String chatId) {
    return _chatStreamControllers.putIfAbsent(
        chatId, () => StreamController<List<DirectChatMessageModel>>.broadcast());
  }

  /// Synchronously retrieve cached in-memory messages for 0ms instant UI rendering
  List<DirectChatMessageModel>? getMemoryMessages(String chatId) {
    if (_chatMemoryCache.containsKey(chatId)) {
      return _chatMemoryCache[chatId];
    }
    return null;
  }

  void _initMainIsolatePort() {
    try {
      _mainIsolateReceivePort?.close();
      IsolateNameServer.removePortNameMapping(_mainIsolatePortName);
      _mainIsolateReceivePort = ReceivePort();
      IsolateNameServer.registerPortWithName(
        _mainIsolateReceivePort!.sendPort,
        _mainIsolatePortName,
      );
      _mainIsolateReceivePort!.listen((dynamic message) {
        if (message is Map<String, dynamic>) {
          final action = message['action'];
          if (action == 'new_quick_reply') {
            final chatId = message['chatId'] as String? ?? '';
            final connectionId = message['connectionId'] as String? ?? '';
            final msgMap = message['message'] as Map<String, dynamic>?;
            if (msgMap != null) {
              final msgId = msgMap['id']?.toString() ?? '';
              final msg = DirectChatMessageModel.fromMap(msgMap, msgId);
              _handleBackgroundQuickReply(chatId, connectionId, msg);
            }
          }
        }
      });
    } catch (e) {
      debugPrint("DirectChatService: Error initializing main isolate port: $e");
    }
  }

  void _handleBackgroundQuickReply(
    String canonicalChatId,
    String connectionId,
    DirectChatMessageModel replyMsg,
  ) {
    for (final k in [canonicalChatId, connectionId]) {
      if (k.isEmpty) continue;
      final currentList = _chatMemoryCache[k] ?? [];
      final idx = currentList.indexWhere((m) => m.id == replyMsg.id);
      if (idx >= 0) {
        currentList[idx] = replyMsg;
      } else {
        currentList.add(replyMsg);
      }
      currentList.sort((a, b) => a.timestamp.compareTo(b.timestamp));
      _chatMemoryCache[k] = currentList;
      if (_chatStreamControllers.containsKey(k)) {
        _chatStreamControllers[k]!.add(List.of(currentList));
      }
    }
    unawaited(_updateConnectionWithLastMessage(canonicalChatId, replyMsg));
  }

  /// Journal recent notification quick reply so any isolate or screen can reliably access it
  static Future<void> journalQuickReply(String chatId, DirectChatMessageModel message) async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.reload();
      final list = sp.getStringList('recent_quick_replies_journal') ?? [];
      final now = DateTime.now().millisecondsSinceEpoch;
      final valid = <String>[];

      for (final item in list) {
        try {
          final parsed = jsonDecode(item) as Map<String, dynamic>;
          final ts = parsed['ts'] as int? ?? 0;
          if (now - ts < 7200000) {
            valid.add(item);
          }
        } catch (_) {}
      }

      valid.add(jsonEncode({
        'chatId': chatId,
        'ts': now,
        'msg': message.toMap(),
      }));
      if (valid.length > 50) valid.removeRange(0, valid.length - 50);
      await sp.setStringList('recent_quick_replies_journal', valid);
    } catch (e) {
      debugPrint("Error journaling quick reply: $e");
    }
  }

  /// Retrieve journaled quick replies for a specific chat
  static Future<List<DirectChatMessageModel>> loadJournaledQuickReplies(String chatId) async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.reload();
      final list = sp.getStringList('recent_quick_replies_journal') ?? [];
      final canon = DirectConnectionModel.canonicalize(chatId);
      final results = <DirectChatMessageModel>[];
      final now = DateTime.now().millisecondsSinceEpoch;

      for (final item in list) {
        try {
          final parsed = jsonDecode(item) as Map<String, dynamic>;
          final itemChatId = parsed['chatId']?.toString() ?? '';
          final ts = parsed['ts'] as int? ?? 0;
          if (now - ts < 7200000 &&
              (itemChatId == chatId ||
                  itemChatId == canon ||
                  DirectConnectionModel.canonicalize(itemChatId) == canon)) {
            final msgMap = parsed['msg'] as Map<String, dynamic>?;
            if (msgMap != null) {
              final id = msgMap['id']?.toString() ?? '';
              results.add(DirectChatMessageModel.fromMap(msgMap, id));
            }
          }
        } catch (_) {}
      }
      return results;
    } catch (_) {
      return [];
    }
  }

  Future<List<DirectChatMessageModel>> _getOrLoadMessages(
      String chatId, {bool forceReload = false}) async {
    final canon = DirectConnectionModel.canonicalize(chatId);
    if (!forceReload && _chatMemoryCache.containsKey(canon) && _chatMemoryCache[canon] != null) {
      return _chatMemoryCache[canon]!;
    }
    if (_loadingFutures.containsKey(canon)) {
      return await _loadingFutures[canon]!;
    }
    final completer = Completer<List<DirectChatMessageModel>>();
    _loadingFutures[canon] = completer.future;

    try {
      final local =
          await ChatLocalStorageService.loadLocalCachedMessages(canon);
      local.removeWhere((m) => m.isExpired);

      final journal = await loadJournaledQuickReplies(canon);
      final current = _chatMemoryCache[canon] ?? _chatMemoryCache[chatId] ?? [];

      final map = <String, DirectChatMessageModel>{};
      void mergeList(List<DirectChatMessageModel> list) {
        for (final m in list) {
          if (m.isExpired || m.id.isEmpty) continue;
          final existing = map[m.id];
          if (existing == null) {
            map[m.id] = m;
          } else {
            final bestStatus = m.status.index > existing.status.index ? m.status : existing.status;
            final mergedExtra = Map<String, dynamic>.from(existing.extraData ?? {});
            if (m.extraData != null) {
              mergedExtra.addAll(m.extraData!);
            }
            if (existing.extraData?['firstOpenedAt'] != null) {
              mergedExtra['firstOpenedAt'] = existing.extraData!['firstOpenedAt'];
            }
            if (existing.extraData?['timerExpiresAt'] != null) {
              mergedExtra['timerExpiresAt'] = existing.extraData!['timerExpiresAt'];
            }
            if (existing.extraData?['isConsumed'] == true) {
              mergedExtra['isConsumed'] = true;
            }
            map[m.id] = m.copyWith(
              status: bestStatus,
              deliveredAt: m.deliveredAt ?? existing.deliveredAt,
              readAt: m.readAt ?? existing.readAt,
              localFilePath: (m.localFilePath != null && m.localFilePath!.isNotEmpty)
                  ? m.localFilePath
                  : existing.localFilePath,
              extraData: mergedExtra,
            );
          }
        }
      }
      mergeList(local);
      mergeList(current);
      mergeList(journal);
      final merged = map.values.toList()..sort((a, b) => a.timestamp.compareTo(b.timestamp));
      _chatMemoryCache[canon] = merged;
      if (chatId != canon) {
        _chatMemoryCache[chatId] = merged;
      }
      completer.complete(merged);
      return merged;
    } catch (e) {
      completer.completeError(e);
      rethrow;
    } finally {
      _loadingFutures.remove(canon);
    }
  }

  /// Reloads messages from disk cache, merges with in-memory messages, and notifies stream
  Future<List<DirectChatMessageModel>> refreshChatMessages(String chatId) async {
    final canon = DirectConnectionModel.canonicalize(chatId);
    final local = await ChatLocalStorageService.loadLocalCachedMessages(canon);
    final alternate = (chatId != canon && chatId.isNotEmpty)
        ? await ChatLocalStorageService.loadLocalCachedMessages(chatId)
        : <DirectChatMessageModel>[];
    final journal = await loadJournaledQuickReplies(canon);
    final current = _chatMemoryCache[canon] ?? _chatMemoryCache[chatId] ?? [];

    final map = <String, DirectChatMessageModel>{};
    void mergeList(List<DirectChatMessageModel> list) {
      for (final m in list) {
        if (m.isExpired || m.id.isEmpty) continue;
        final existing = map[m.id];
        if (existing == null) {
          map[m.id] = m;
        } else {
          final bestStatus = m.status.index > existing.status.index ? m.status : existing.status;
          final mergedExtra = Map<String, dynamic>.from(existing.extraData ?? {});
          if (m.extraData != null) {
            mergedExtra.addAll(m.extraData!);
          }
          if (existing.extraData?['firstOpenedAt'] != null) {
            mergedExtra['firstOpenedAt'] = existing.extraData!['firstOpenedAt'];
          }
          if (existing.extraData?['timerExpiresAt'] != null) {
            mergedExtra['timerExpiresAt'] = existing.extraData!['timerExpiresAt'];
          }
          if (existing.extraData?['isConsumed'] == true) {
            mergedExtra['isConsumed'] = true;
          }
          map[m.id] = m.copyWith(
            status: bestStatus,
            deliveredAt: m.deliveredAt ?? existing.deliveredAt,
            readAt: m.readAt ?? existing.readAt,
            localFilePath: (m.localFilePath != null && m.localFilePath!.isNotEmpty)
                ? m.localFilePath
                : existing.localFilePath,
            extraData: mergedExtra,
          );
        }
      }
    }
    mergeList(local);
    mergeList(alternate);
    mergeList(current);
    mergeList(journal);
    final merged = map.values.toList()..sort((a, b) => a.timestamp.compareTo(b.timestamp));
    _chatMemoryCache[canon] = merged;
    if (chatId != canon) {
      _chatMemoryCache[chatId] = merged;
    }
    if (_chatStreamControllers.containsKey(canon)) {
      _chatStreamControllers[canon]!.add(List.of(merged));
    }
    if (chatId != canon && _chatStreamControllers.containsKey(chatId)) {
      _chatStreamControllers[chatId]!.add(List.of(merged));
    }
    return merged;
  }

  /// Helper: Deterministic Connection ID between 2 users
  static String getConnectionId(String uid1, String uid2) {
    return DirectConnectionModel.getCanonicalId(uid1, uid2);
  }

  /// Generate or retrieve 6-digit Connect Code for a user (Cloudflare Edge 0ms + Go Server)
  Future<String> getOrGenerateUserConnectCode(UserModel user) async {
    // 1. Try registering on Cloudflare Edge (0ms cold start, serverless persistence)
    final cfCode = await CloudflareDbService.instance.generateConnectCode(user);
    // Also register on Go server
    unawaited(_relay.generateConnectCode(user));

    if (cfCode != null && cfCode.isNotEmpty) {
      return cfCode;
    }

    final code = await _relay.generateConnectCode(user);
    if (code != null && code.isNotEmpty) {
      return code;
    }
    // Fallback: Deterministic 6-digit code derived from UID hash
    final hash = user.uid.hashCode.abs();
    return (100000 + (hash % 900000)).toString();
  }

  /// Send a Connection Request to a user by 6-digit code or UID
  Future<DirectConnectionModel> connectWithUser({
    required UserModel currentUser,
    required String targetCodeOrUid,
  }) async {
    String targetUid = targetCodeOrUid.trim();
    String targetName = 'Friend';
    String targetPhoto = '';

    if (targetUid.length == 6 && int.tryParse(targetUid) != null) {
      // 1. Try resolving via Cloudflare Edge (0ms cold start)
      var info = await CloudflareDbService.instance.resolveConnectCode(targetUid);
      // 2. Fallback to Go Server
      if (info == null || info['userId'] == null) {
        info = await _relay.resolveConnectCode(targetUid);
      }

      if (info != null && info['userId'] != null) {
        targetUid = info['userId'].toString();
        targetName = (info['userName'] != null && info['userName'].toString().trim().isNotEmpty)
            ? info['userName'].toString()
            : 'Friend';
        targetPhoto = info['userPhoto']?.toString() ?? '';
      } else {
        throw Exception("Invalid or expired 6-digit Connect Code!");
      }
    }

    if (targetUid == currentUser.uid) {
      throw Exception("You cannot connect with your own code!");
    }

    await _ensureConnectionsLoaded();

    final connectionId = getConnectionId(currentUser.uid, targetUid);

    // Check if already exists by connectionId or by peer user ID
    final existingIdx = _connectionsCache.indexWhere((c) =>
        c.connectionId == connectionId ||
        c.getOtherUserId(currentUser.uid) == targetUid);

    if (existingIdx >= 0) {
      final existing = _connectionsCache[existingIdx];
      // If already connected or already pending, return existing without duplicating
      if (existing.isConnected || existing.isPending) {
        return existing;
      }
    }

    final isUser1 = currentUser.uid.compareTo(targetUid) < 0;

    final newConn = DirectConnectionModel(
      connectionId: connectionId,
      user1Id: isUser1 ? currentUser.uid : targetUid,
      user1Name: isUser1 ? currentUser.displayName : targetName,
      user1Photo: isUser1 ? currentUser.photoUrl : targetPhoto,
      user2Id: isUser1 ? targetUid : currentUser.uid,
      user2Name: isUser1 ? targetName : currentUser.displayName,
      user2Photo: isUser1 ? targetPhoto : currentUser.photoUrl,
      status: 'pending',
      requestedBy: currentUser.uid,
      lastMessage: '👋 Connection request sent',
      lastMessageType: DirectMessageType.connectionRequest.name,
      lastMessageSenderId: currentUser.uid,
      lastMessageTime: DateTime.now(),
      unreadCountUser1: 0,
      unreadCountUser2: 0,
      createdAt: DateTime.now(),
      disappearingTimerHours: 0,
    );

    if (existingIdx >= 0) {
      _connectionsCache[existingIdx] = newConn;
    } else {
      _connectionsCache.insert(0, newConn);
    }

    await ChatLocalStorageService.cacheConnectionsLocally(_connectionsCache);
    _connectionsStreamController.add(List.of(_connectionsCache));
    unawaited(_backupConnectionsToCloud(currentUser.uid));

    // Send connection request wire message via Go Server WebSocket Relay
    try {
      await sendMessage(
        connectionId: connectionId,
        sender: currentUser,
        receiverId: targetUid,
        text: '👋 Sent you a connection request!',
        type: DirectMessageType.connectionRequest,
      );
    } catch (e) {
      debugPrint("Error dispatching connection request message: $e");
    }

    return newConn;
  }

  /// Accept incoming Connection Request
  Future<DirectConnectionModel?> acceptConnectionRequest({
    required UserModel currentUser,
    required String connectionId,
  }) async {
    await _ensureConnectionsLoaded();

    final idx = _connectionsCache.indexWhere((c) =>
        c.connectionId == connectionId ||
        DirectConnectionModel.getCanonicalId(c.user1Id, c.user2Id) == connectionId);
    if (idx < 0) return null;

    final conn = _connectionsCache[idx];
    final otherUid = conn.getOtherUserId(currentUser.uid);

    final updated = conn.copyWith(
      status: 'connected',
      lastMessage: '🎉 Connection request accepted! Start chatting.',
      lastMessageType: DirectMessageType.connectionAccepted.name,
      lastMessageSenderId: currentUser.uid,
      lastMessageTime: DateTime.now(),
    );

    _connectionsCache[idx] = updated;
    await ChatLocalStorageService.cacheConnectionsLocally(_connectionsCache);
    _connectionsStreamController.add(List.of(_connectionsCache));
    unawaited(_backupConnectionsToCloud(currentUser.uid));

    // Notify the other user via WebSocket Relay
    try {
      await sendMessage(
        connectionId: conn.connectionId,
        sender: currentUser,
        receiverId: otherUid,
        text: '🎉 Accepted your connection request! We can now chat securely.',
        type: DirectMessageType.connectionAccepted,
      );
    } catch (e) {
      debugPrint("Error sending connection accept notice: $e");
    }

    return updated;
  }

  /// Decline / Remove Connection Request
  Future<bool> declineConnectionRequest({
    required UserModel currentUser,
    required String connectionId,
  }) async {
    await _ensureConnectionsLoaded();

    final idx = _connectionsCache.indexWhere((c) =>
        c.connectionId == connectionId ||
        DirectConnectionModel.getCanonicalId(c.user1Id, c.user2Id) == connectionId);
    if (idx >= 0) {
      final removed = _connectionsCache.removeAt(idx);
      await ChatLocalStorageService.cacheConnectionsLocally(_connectionsCache);
      await ChatLocalStorageService.deleteConnectionLocally(removed.connectionId);
      _connectionsStreamController.add(List.of(_connectionsCache));
      unawaited(_backupConnectionsToCloud(currentUser.uid));
      return true;
    }
    return false;
  }

  /// Delete / Remove a Connection completely
  Future<bool> deleteConnection({
    required UserModel currentUser,
    required String connectionId,
  }) async {
    await _ensureConnectionsLoaded();

    final idx = _connectionsCache.indexWhere((c) =>
        c.connectionId == connectionId ||
        DirectConnectionModel.getCanonicalId(c.user1Id, c.user2Id) == connectionId);
    if (idx >= 0) {
      final removed = _connectionsCache.removeAt(idx);
      await ChatLocalStorageService.cacheConnectionsLocally(_connectionsCache);
      await ChatLocalStorageService.deleteConnectionLocally(removed.connectionId);
      _chatMemoryCache.remove(removed.connectionId);
      _connectionsStreamController.add(List.of(_connectionsCache));
      unawaited(_backupConnectionsToCloud(currentUser.uid));
      return true;
    }
    return false;
  }

  /// 🚫 Block a user / contact
  Future<DirectConnectionModel?> blockUser({
    required UserModel currentUser,
    required String connectionId,
    required String targetUserId,
    String targetUserName = '',
    String targetUserPhoto = '',
  }) async {
    await _ensureConnectionsLoaded();

    final idx = _connectionsCache.indexWhere((c) =>
        c.connectionId == connectionId ||
        DirectConnectionModel.getCanonicalId(c.user1Id, c.user2Id) == connectionId);
    if (idx < 0) return null;

    final conn = _connectionsCache[idx];
    final otherUid = targetUserId.isNotEmpty ? targetUserId : conn.getOtherUserId(currentUser.uid);
    final otherName = targetUserName.isNotEmpty ? targetUserName : conn.getOtherUserName(currentUser.uid);
    final otherPhoto = targetUserPhoto.isNotEmpty ? targetUserPhoto : conn.getOtherUserPhoto(currentUser.uid);

    final updated = conn.copyWith(
      status: 'blocked',
      blockedBy: currentUser.uid,
    );

    _connectionsCache[idx] = updated;
    await ChatLocalStorageService.cacheConnectionsLocally(_connectionsCache);
    await ChatLocalStorageService.addBlockedUserLocally(BlockedUserModel(
      userId: otherUid,
      userName: otherName,
      userPhoto: otherPhoto,
      connectionId: conn.connectionId,
      blockedAt: DateTime.now(),
    ));
    _connectionsStreamController.add(List.of(_connectionsCache));
    unawaited(_backupConnectionsToCloud(currentUser.uid));

    // Broadcast wire status to peer
    try {
      _relay.sendMessageStatus('user_blocked', {
        'connectionId': conn.connectionId,
        'blockedBy': currentUser.uid,
      }, targetId: otherUid);
    } catch (_) {}

    return updated;
  }

  /// 🔓 Unblock a user / contact
  Future<DirectConnectionModel?> unblockUser({
    required UserModel currentUser,
    required String connectionId,
    required String targetUserId,
  }) async {
    await _ensureConnectionsLoaded();

    final idx = _connectionsCache.indexWhere((c) =>
        c.connectionId == connectionId ||
        DirectConnectionModel.getCanonicalId(c.user1Id, c.user2Id) == connectionId);
    if (idx < 0) return null;

    final conn = _connectionsCache[idx];
    final otherUid = targetUserId.isNotEmpty ? targetUserId : conn.getOtherUserId(currentUser.uid);

    final updated = conn.copyWith(
      status: 'connected',
      blockedBy: '',
    );

    _connectionsCache[idx] = updated;
    await ChatLocalStorageService.cacheConnectionsLocally(_connectionsCache);
    await ChatLocalStorageService.removeBlockedUserLocally(otherUid);
    _connectionsStreamController.add(List.of(_connectionsCache));
    unawaited(_backupConnectionsToCloud(currentUser.uid));

    // Broadcast wire status to peer
    try {
      _relay.sendMessageStatus('user_unblocked', {
        'connectionId': conn.connectionId,
        'unblockedBy': currentUser.uid,
      }, targetId: otherUid);
    } catch (_) {}

    return updated;
  }

  /// Get list of all blocked contacts
  Future<List<BlockedUserModel>> getBlockedUsers(String myUid) async {
    try {
      final local = await ChatLocalStorageService.loadLocalBlockedUsers();
      if (local.isNotEmpty) return local;

      // Fallback: derive from cached connections
      await _ensureConnectionsLoaded();
      final blockedFromConns = _connectionsCache
          .where((c) => c.isBlockedByMe(myUid))
          .map((c) => BlockedUserModel(
                userId: c.getOtherUserId(myUid),
                userName: c.getOtherUserName(myUid),
                userPhoto: c.getOtherUserPhoto(myUid),
                connectionId: c.connectionId,
                blockedAt: DateTime.now(),
              ))
          .toList();

      if (blockedFromConns.isNotEmpty) {
        await ChatLocalStorageService.cacheBlockedUsersLocally(blockedFromConns);
      }
      return blockedFromConns;
    } catch (e) {
      debugPrint("getBlockedUsers error: $e");
      return [];
    }
  }

  /// Synchronously inject optimistic message into in-memory cache to guarantee 0ms instant display
  void injectOptimisticMessageSync(String chatId, DirectChatMessageModel msg) {
    final canon = DirectConnectionModel.canonicalize(chatId);
    final list = _chatMemoryCache[canon] ?? <DirectChatMessageModel>[];
    if (!list.any((m) => m.id == msg.id)) {
      list.add(msg);
      _chatMemoryCache[canon] = list;
    }
    _getChatController(canon).add(List.of(list));
    _updateConnectionWithLastMessage(canon, msg);
  }

  /// Mark message as sent locally when transmitted over network
  void markMessageAsSentLocally(String chatId, String messageId) {
    if (chatId.isEmpty || messageId.isEmpty) return;
    final canon = DirectConnectionModel.canonicalize(chatId);
    final messages = _chatMemoryCache[canon] ?? _chatMemoryCache[chatId];
    if (messages != null) {
      final idx = messages.indexWhere((m) => m.id == messageId);
      if (idx >= 0 && messages[idx].status == MessageDeliveryStatus.sending) {
        messages[idx] = messages[idx].copyWith(status: MessageDeliveryStatus.sent);
        _getChatController(canon).add(List.of(messages));
        if (chatId != canon) {
          _getChatController(chatId).add(List.of(messages));
        }
        unawaited(ChatLocalStorageService.cacheMessagesLocally(
          chatId: canon,
          messages: messages,
        ));
        if (chatId != canon) {
          unawaited(ChatLocalStorageService.cacheMessagesLocally(
            chatId: chatId,
            messages: messages,
          ));
        }
      }
    }
  }

  /// Transmit a pre-created optimistic message via E2EE WebSocket and persist to storage.
  /// Returns true only if transmitted over network (WebSocket or Cloudflare HTTP).
  /// If offline / data off, returns false and keeps status as sending (loading icon).
  Future<bool> sendPrecreatedMessage({
    required DirectChatMessageModel message,
    required String connectionId,
  }) async {
    final effectiveChatId = message.chatId.isNotEmpty
        ? message.chatId
        : DirectConnectionModel.canonicalize(connectionId);
    try {
      final encryptedText = ChatEncryptionService.encryptText(message.text, effectiveChatId);
      final outgoingWireMsg = message.copyWith(
        chatId: effectiveChatId,
        text: encryptedText,
        status: MessageDeliveryStatus.sent,
      );

      final wsSent = _relay.sendChatMessage(outgoingWireMsg);

      final cloudMsgPayload = {
        'id': outgoingWireMsg.id,
        'chatId': outgoingWireMsg.chatId,
        'senderId': outgoingWireMsg.senderId,
        'senderName': outgoingWireMsg.senderName,
        'senderPhoto': outgoingWireMsg.senderPhoto,
        'recipientId': message.receiverId,
        'text': outgoingWireMsg.text,
        'previewText': message.text,
        'type': outgoingWireMsg.type.name,
        'mediaUrl': outgoingWireMsg.mediaUrl,
        'expiresAt': outgoingWireMsg.expiresAt?.millisecondsSinceEpoch,
        'mediaDurationSeconds': outgoingWireMsg.mediaDurationSeconds ?? 0,
        'fileSizeBytes': outgoingWireMsg.fileSizeBytes ?? 0,
        'fileHash': outgoingWireMsg.fileHash,
        'replyToMessageId': outgoingWireMsg.replyToMessageId,
        'replyToText': outgoingWireMsg.replyToText,
        'replyToSenderName': outgoingWireMsg.replyToSenderName,
        'extraData': outgoingWireMsg.extraData,
        'status': 'sent',
        'timestamp': outgoingWireMsg.createdAt.millisecondsSinceEpoch,
      };

      bool httpSent = false;
      if (wsSent) {
        unawaited(CloudflareDbService.instance.sendDirectMessageCloud(cloudMsgPayload));
      } else {
        httpSent = await CloudflareDbService.instance.sendDirectMessageCloud(cloudMsgPayload);
      }

      final isActuallySent = wsSent || httpSent;

      if (isActuallySent) {
        markMessageAsSentLocally(effectiveChatId, message.id);
        if (connectionId.isNotEmpty && connectionId != effectiveChatId) {
          markMessageAsSentLocally(connectionId, message.id);
        }
        unawaited(AppSoundService.playMessageSentSound());
      } else {
        debugPrint("⏳ Message ${message.id} buffered locally in outbox — data off / offline.");
      }

      final curList = _chatMemoryCache[effectiveChatId] ?? [];
      await ChatLocalStorageService.cacheMessagesLocally(
        chatId: effectiveChatId,
        messages: curList,
      );
      if (connectionId.isNotEmpty && connectionId != effectiveChatId) {
        await ChatLocalStorageService.cacheMessagesLocally(
          chatId: connectionId,
          messages: curList,
        );
      }
      return isActuallySent;
    } catch (e) {
      debugPrint("sendPrecreatedMessage error: $e");
      return false;
    }
  }

  /// Send an End-to-End Encrypted Message
  /// 0ms Optimistic Local Delivery + Background E2EE WebSocket Transmission
  Future<DirectChatMessageModel> sendMessage({
    required String connectionId,
    required UserModel sender,
    required String receiverId,
    required String text,
    DirectMessageType type = DirectMessageType.text,
    String? mediaUrl,
    String? localFilePath,
    DateTime? expiresAt,
    int? mediaDurationSeconds,
    int? fileSizeBytes,
    String? fileHash,
    String? replyToMessageId,
    String? replyToText,
    String? replyToSenderName,
    Map<String, dynamic>? extraData,
  }) async {
    final effectiveChatId = (sender.uid.isNotEmpty && receiverId.isNotEmpty && sender.uid != receiverId)
        ? DirectConnectionModel.getCanonicalId(sender.uid, receiverId)
        : DirectConnectionModel.canonicalize(connectionId);

    await _ensureConnectionsLoaded();
    final connIdx = _connectionsCache.indexWhere((c) =>
        c.connectionId == effectiveChatId ||
        c.connectionId == connectionId ||
        DirectConnectionModel.getCanonicalId(c.user1Id, c.user2Id) == effectiveChatId);
    if (connIdx >= 0) {
      final conn = _connectionsCache[connIdx];
      if (conn.isBlockedByMe(sender.uid)) {
        throw Exception("You have blocked this contact. Unblock to send messages.");
      }
      if (conn.isBlockedByOther(sender.uid)) {
        throw Exception("You cannot send messages to this contact.");
      }
    }

    final msgId = generateMessageId(sender.uid);

    // ⚡ Calculate disappearing message expiry if active
    DateTime? effectiveExpiresAt = expiresAt;
    if (effectiveExpiresAt == null) {
      if (connIdx >= 0 && _connectionsCache[connIdx].disappearingTimerHours > 0) {
        effectiveExpiresAt = DateTime.now().add(
            Duration(hours: _connectionsCache[connIdx].disappearingTimerHours));
      }
    }

    // ⚡ 1. 0ms Optimistic Local Message Creation
    final localDisplayMsg = DirectChatMessageModel(
      id: msgId,
      chatId: effectiveChatId,
      senderId: sender.uid,
      senderName: sender.displayName,
      senderPhoto: sender.photoUrl,
      receiverId: receiverId,
      text: text,
      type: type,
      mediaUrl: mediaUrl,
      localFilePath: localFilePath,
      expiresAt: effectiveExpiresAt,
      mediaDurationSeconds: mediaDurationSeconds,
      fileSizeBytes: fileSizeBytes,
      fileHash: fileHash,
      status: MessageDeliveryStatus.sending, // Initial pending 0ms status
      timestamp: DateTime.now(),
      replyToMessageId: replyToMessageId,
      replyToText: replyToText,
      replyToSenderName: replyToSenderName,
      reactions: const {},
      isDeleted: false,
      extraData: extraData,
    );

    // ⚡ 2. Immediately inject into in-memory list (0ms UI latency!)
    final messages = await _getOrLoadMessages(effectiveChatId);
    if (!messages.any((m) => m.id == localDisplayMsg.id)) {
      messages.add(localDisplayMsg);
    }
    _chatMemoryCache[effectiveChatId] = messages;
    _getChatController(effectiveChatId).add(List.of(messages));
    if (connectionId.isNotEmpty && connectionId != effectiveChatId) {
      _chatMemoryCache[connectionId] = messages;
      _getChatController(connectionId).add(List.of(messages));
    }

    // Update connection preview in conversation list immediately
    _updateConnectionWithLastMessage(effectiveChatId, localDisplayMsg);

    // 🚀 3. Background Async Worker: E2EE Encryption + Go WebSocket Relay + Disk Cache
    unawaited(() async {
      try {
        final encryptedText =
            ChatEncryptionService.encryptText(text, effectiveChatId);

        final outgoingWireMsg = localDisplayMsg.copyWith(
          chatId: effectiveChatId,
          text: encryptedText,
          status: MessageDeliveryStatus.sent,
        );

        // Transmit via Go Server WebSocket Relay
        final wsSent = _relay.sendChatMessage(outgoingWireMsg);

        // ☁️ Persist to Cloudflare D1 Database & Trigger FCM Push Notification
        final cloudMsgPayload = {
          'id': outgoingWireMsg.id,
          'chatId': outgoingWireMsg.chatId,
          'senderId': outgoingWireMsg.senderId,
          'senderName': outgoingWireMsg.senderName,
          'senderPhoto': outgoingWireMsg.senderPhoto,
          'recipientId': receiverId,
          'text': outgoingWireMsg.text,
          'previewText': text,
          'type': outgoingWireMsg.type.name,
          'mediaUrl': outgoingWireMsg.mediaUrl,
          'expiresAt': outgoingWireMsg.expiresAt?.millisecondsSinceEpoch,
          'mediaDurationSeconds': outgoingWireMsg.mediaDurationSeconds ?? 0,
          'fileSizeBytes': outgoingWireMsg.fileSizeBytes ?? 0,
          'fileHash': outgoingWireMsg.fileHash,
          'replyToMessageId': outgoingWireMsg.replyToMessageId,
          'replyToText': outgoingWireMsg.replyToText,
          'replyToSenderName': outgoingWireMsg.replyToSenderName,
          'extraData': outgoingWireMsg.extraData,
          'status': 'sent',
          'timestamp': outgoingWireMsg.createdAt.millisecondsSinceEpoch,
        };

        bool httpSent = false;
        if (wsSent) {
          unawaited(CloudflareDbService.instance.sendDirectMessageCloud(cloudMsgPayload));
        } else {
          httpSent = await CloudflareDbService.instance.sendDirectMessageCloud(cloudMsgPayload);
        }

        final isActuallySent = wsSent || httpSent;
        if (isActuallySent) {
          markMessageAsSentLocally(effectiveChatId, msgId);
          if (connectionId.isNotEmpty && connectionId != effectiveChatId) {
            markMessageAsSentLocally(connectionId, msgId);
          }
          unawaited(AppSoundService.playMessageSentSound());
        } else {
          debugPrint("⏳ Message $msgId buffered locally in outbox — offline/data off.");
        }

        // Save initial sending state to local phone storage
        final curList = _chatMemoryCache[effectiveChatId] ?? [];
        await ChatLocalStorageService.cacheMessagesLocally(
          chatId: effectiveChatId,
          messages: curList,
        );
        if (connectionId.isNotEmpty && connectionId != effectiveChatId) {
          await ChatLocalStorageService.cacheMessagesLocally(
            chatId: connectionId,
            messages: curList,
          );
        }

        // Schedule progressive fast delivery status checks (at 1.5s, 3.5s, 7s)
        // Only queries if message is not already delivered/read via instant WebSocket
        for (final delayMs in [1500, 3500, 7000]) {
          Future.delayed(Duration(milliseconds: delayMs), () {
            final curMsgs = _chatMemoryCache[connectionId];
            final thisMsg = curMsgs?.firstWhere((m) => m.id == msgId, orElse: () => localDisplayMsg);
            if (thisMsg != null && thisMsg.status != MessageDeliveryStatus.delivered && thisMsg.status != MessageDeliveryStatus.read) {
              unawaited(syncPendingMessageStatuses(specificChatId: connectionId));
            }
          });
        }
      } catch (e) {
        debugPrint("Background send message error: $e");
      }
    }());

    return localDisplayMsg;
  }

  /// 📞 Record a Call Log in the Chat History (WhatsApp Style)
  Future<DirectChatMessageModel> recordCallLog({
    required String callerId,
    required String callerName,
    String callerPhoto = '',
    required String receiverId,
    required String receiverName,
    String receiverPhoto = '',
    required bool isVideo,
    required String callStatus, // 'ended', 'declined', 'missed', 'unanswered'
    int durationSeconds = 0,
  }) async {
    final connectionId = DirectConnectionModel.getCanonicalId(callerId, receiverId);
    final myUid = _relay.currentUser?.uid ?? '';
    final isMeCaller = callerId == myUid;

    String logText = isVideo ? "Video call" : "Voice call";
    if (callStatus == 'missed') {
      logText = isMeCaller ? "Unanswered call" : (isVideo ? "Missed video call" : "Missed call");
    } else if (callStatus == 'declined') {
      logText = "Declined call";
    } else if (durationSeconds > 0) {
      final mins = durationSeconds ~/ 60;
      final secs = durationSeconds % 60;
      final durStr = mins > 0 ? "${mins}m ${secs}s" : "${secs}s";
      logText = isVideo ? "Video call ($durStr)" : "Voice call ($durStr)";
    }

    final msgId = "call_${callerId}_${DateTime.now().millisecondsSinceEpoch}";
    final callLogMsg = DirectChatMessageModel(
      id: msgId,
      chatId: connectionId,
      senderId: callerId,
      senderName: callerName,
      senderPhoto: callerPhoto,
      receiverId: receiverId,
      text: logText,
      type: DirectMessageType.callLog,
      status: MessageDeliveryStatus.read,
      timestamp: DateTime.now(),
      extraData: {
        'callType': isVideo ? 'video' : 'audio',
        'callStatus': callStatus,
        'durationSeconds': durationSeconds,
        'callerId': callerId,
        'callerName': callerName,
        'callerPhoto': callerPhoto,
        'receiverId': receiverId,
        'receiverName': receiverName,
        'receiverPhoto': receiverPhoto,
      },
    );

    // Save locally to storage & memory cache
    final messages = await _getOrLoadMessages(connectionId);
    messages.add(callLogMsg);
    _chatMemoryCache[connectionId] = messages;
    await ChatLocalStorageService.cacheMessagesLocally(
      chatId: connectionId,
      messages: messages,
    );
    _getChatController(connectionId).add(List.of(messages));

    // Update conversation preview in recent list
    _updateConnectionWithLastMessage(connectionId, callLogMsg);

    // 🚀 Cloud Sync + FCM Missed Call Push Notification Dispatch
    if (isMeCaller) {
      unawaited(() async {
        try {
          // 1. Relay callLog message over Go WebSocket
          _relay.sendChatMessage(callLogMsg.copyWith(status: MessageDeliveryStatus.sent));

          // 2. Persist callLog to Cloudflare D1 so receiver gets it when sync happens
          final cloudMsgPayload = {
            'id': callLogMsg.id,
            'chatId': callLogMsg.chatId,
            'senderId': callLogMsg.senderId,
            'senderName': callLogMsg.senderName,
            'senderPhoto': callLogMsg.senderPhoto,
            'recipientId': receiverId,
            'text': callLogMsg.text,
            'previewText': isVideo ? "📹 Missed Video Call" : "📞 Missed Voice Call",
            'type': DirectMessageType.callLog.name,
            'extraData': callLogMsg.extraData,
            'status': 'sent',
            'timestamp': callLogMsg.createdAt.millisecondsSinceEpoch,
          };
          await CloudflareDbService.instance.sendDirectMessageCloud(cloudMsgPayload);

          // 3. If the call was missed or unanswered, send dedicated FCM push notification
          if (callStatus == 'missed' || callStatus == 'unanswered') {
            await CloudflareDbService.instance.sendMissedCallPushNotification(
              targetUserId: receiverId,
              callerId: callerId,
              callerName: callerName,
              callerPhoto: callerPhoto,
              isVideo: isVideo,
              callId: msgId,
              connectionId: connectionId,
            );
          }
        } catch (e) {
          debugPrint("recordCallLog cloud sync/notification error: $e");
        }
      }());
    }

    return callLogMsg;
  }

  /// ⚡ Add optimistic media message immediately to UI (0ms local rendering)
  Future<DirectChatMessageModel> addOptimisticMediaMessage({
    required String connectionId,
    required UserModel sender,
    required String receiverId,
    required DirectMessageType type,
    required String localFilePath,
    String? mediaUrl,
    String text = "📷 Photo",
    String? replyToMessageId,
    String? replyToText,
    String? replyToSenderName,
    Map<String, dynamic>? extraData,
  }) async {
    final effectiveChatId = (sender.uid.isNotEmpty && receiverId.isNotEmpty && sender.uid != receiverId)
        ? DirectConnectionModel.getCanonicalId(sender.uid, receiverId)
        : DirectConnectionModel.canonicalize(connectionId);

    final msgId = generateMessageId(sender.uid);

    DateTime? effectiveExpiresAt;
    final connIdx = _connectionsCache.indexWhere((c) =>
        c.connectionId == effectiveChatId ||
        c.connectionId == connectionId ||
        DirectConnectionModel.getCanonicalId(c.user1Id, c.user2Id) == effectiveChatId);
    if (connIdx >= 0 && _connectionsCache[connIdx].disappearingTimerHours > 0) {
      effectiveExpiresAt = DateTime.now().add(
          Duration(hours: _connectionsCache[connIdx].disappearingTimerHours));
    }

    final isSticker = extraData?['isSticker'] == true ||
        extraData?['format'] == 'sticker';
    final resolvedText = isSticker && (text.isEmpty || text == "📷 Photo")
        ? "Sticker"
        : text;

    final optimisticMsg = DirectChatMessageModel(
      id: msgId,
      chatId: effectiveChatId,
      senderId: sender.uid,
      senderName: sender.displayName,
      senderPhoto: sender.photoUrl,
      receiverId: receiverId,
      text: resolvedText,
      type: type,
      mediaUrl: mediaUrl,
      localFilePath: localFilePath,
      expiresAt: effectiveExpiresAt,
      mediaDurationSeconds: extraData?['durationSeconds'] as int?,
      fileSizeBytes: extraData?['fileSizeBytes'] as int?,
      status: MessageDeliveryStatus.sending, // 0ms Instant Loading State
      timestamp: DateTime.now(),
      replyToMessageId: replyToMessageId,
      replyToText: replyToText,
      replyToSenderName: replyToSenderName,
      reactions: const {},
      isDeleted: false,
      extraData: extraData,
    );

    final messages = await _getOrLoadMessages(effectiveChatId);
    if (!messages.any((m) => m.id == optimisticMsg.id)) {
      messages.add(optimisticMsg);
    }
    _chatMemoryCache[effectiveChatId] = messages;
    _getChatController(effectiveChatId).add(List.of(messages));
    if (connectionId.isNotEmpty && connectionId != effectiveChatId) {
      _chatMemoryCache[connectionId] = messages;
      _getChatController(connectionId).add(List.of(messages));
    }
    _updateConnectionWithLastMessage(effectiveChatId, optimisticMsg);

    // 🔊 Audio feedback: Message Sent Sound
    unawaited(AppSoundService.playMessageSentSound());

    return optimisticMsg;
  }

  /// 🚀 Finalize media message after background compression & R2 upload
  Future<bool> finalizeMediaMessage({
    required String connectionId,
    required String messageId,
    String? mediaUrl,
    required String localFilePath,
    required int fileSizeBytes,
    String? fileHash,
    DateTime? expiresAt,
    Map<String, dynamic>? extraData,
  }) async {
    // 🛡️ CRITICAL GUARD: Media MUST only be sent if upload to R2 was successful and mediaUrl is non-empty!
    if (mediaUrl == null || mediaUrl.trim().isEmpty) {
      debugPrint("❌ finalizeMediaMessage: mediaUrl is null or empty. Upload not complete! Marking message failed.");
      await markMessageFailed(connectionId, messageId);
      return false;
    }

    final canon = DirectConnectionModel.canonicalize(connectionId);
    List<DirectChatMessageModel> messages = _chatMemoryCache[canon] ??
        _chatMemoryCache[connectionId] ??
        await _getOrLoadMessages(canon);
    int idx = messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) {
      for (final entry in _chatMemoryCache.entries) {
        final found = entry.value.indexWhere((m) => m.id == messageId);
        if (found >= 0) {
          messages = entry.value;
          idx = found;
          break;
        }
      }
    }
    if (idx < 0) {
      debugPrint("⚠️ finalizeMediaMessage: Message $messageId not found in memory!");
      return false;
    }

    final existing = messages[idx];
    final updatedExtra = Map<String, dynamic>.from(existing.extraData ?? {});
    if (extraData != null) {
      updatedExtra.addAll(extraData);
    }

    final effectiveChatId = existing.chatId.isNotEmpty
        ? existing.chatId
        : ((existing.senderId.isNotEmpty && existing.recipientId.isNotEmpty && existing.senderId != existing.recipientId)
            ? DirectConnectionModel.getCanonicalId(existing.senderId, existing.recipientId)
            : canon);

    final finalizedMsg = existing.copyWith(
      chatId: effectiveChatId,
      mediaUrl: mediaUrl,
      localFilePath: localFilePath,
      fileSizeBytes: fileSizeBytes,
      fileHash: fileHash ?? existing.fileHash,
      expiresAt: expiresAt ?? existing.expiresAt,
      extraData: updatedExtra,
    );

    messages[idx] = finalizedMsg;
    _chatMemoryCache[effectiveChatId] = messages;
    _getChatController(effectiveChatId).add(List.of(messages));
    if (connectionId.isNotEmpty && connectionId != effectiveChatId) {
      _chatMemoryCache[connectionId] = messages;
      _getChatController(connectionId).add(List.of(messages));
    }

    // Update connection preview
    _updateConnectionWithLastMessage(effectiveChatId, finalizedMsg);

    // Save permanently to local storage in background
    unawaited(ChatLocalStorageService.cacheMessagesLocally(
      chatId: effectiveChatId,
      messages: List.of(messages),
    ));
    if (connectionId.isNotEmpty && connectionId != effectiveChatId) {
      unawaited(ChatLocalStorageService.cacheMessagesLocally(
        chatId: connectionId,
        messages: List.of(messages),
      ));
    }

    bool isActuallySent = false;
    // Transmit via Go WebSocket Relay with E2EE immediately
    try {
      final encryptedText =
          ChatEncryptionService.encryptText(finalizedMsg.text, effectiveChatId);

      final outgoingWireMsg = finalizedMsg.copyWith(
        chatId: effectiveChatId,
        text: encryptedText,
        status: MessageDeliveryStatus.sent,
      );
      final wsSent = _relay.sendChatMessage(outgoingWireMsg);

      // Persist to Cloudflare D1 Database & Trigger FCM Push Notification
      final cloudMsgPayload = {
        'id': outgoingWireMsg.id,
        'chatId': outgoingWireMsg.chatId,
        'senderId': outgoingWireMsg.senderId,
        'senderName': outgoingWireMsg.senderName,
        'senderPhoto': outgoingWireMsg.senderPhoto,
        'recipientId': outgoingWireMsg.recipientId,
        'text': outgoingWireMsg.text,
        'previewText': finalizedMsg.isSticker
            ? 'Sticker'
            : (finalizedMsg.type == DirectMessageType.image
                ? '📷 Photo'
                : (finalizedMsg.type == DirectMessageType.video
                    ? '🎥 Video'
                    : (finalizedMsg.type == DirectMessageType.audio
                        ? '🎤 Voice message'
                        : (finalizedMsg.type == DirectMessageType.location
                            ? '📍 Location'
                            : finalizedMsg.text)))),
        'type': outgoingWireMsg.type.name,
        'mediaUrl': outgoingWireMsg.mediaUrl,
        'mediaDurationSeconds': outgoingWireMsg.mediaDurationSeconds ?? 0,
        'fileSizeBytes': outgoingWireMsg.fileSizeBytes ?? fileSizeBytes,
        'replyToMessageId': outgoingWireMsg.replyToMessageId,
        'replyToText': outgoingWireMsg.replyToText,
        'replyToSenderName': outgoingWireMsg.replyToSenderName,
        'extraData': outgoingWireMsg.extraData,
        'status': 'sent',
        'timestamp': outgoingWireMsg.createdAt.millisecondsSinceEpoch,
      };

      bool httpSent = false;
      if (wsSent) {
        unawaited(CloudflareDbService.instance.sendDirectMessageCloud(cloudMsgPayload));
      } else {
        httpSent = await CloudflareDbService.instance.sendDirectMessageCloud(cloudMsgPayload);
      }

      isActuallySent = wsSent || httpSent;

      if (isActuallySent) {
        markMessageAsSentLocally(effectiveChatId, messageId);
        if (connectionId.isNotEmpty && connectionId != effectiveChatId) {
          markMessageAsSentLocally(connectionId, messageId);
        }
        unawaited(AppSoundService.playMessageSentSound());
      } else {
        debugPrint("⏳ Media message $messageId buffered locally in outbox — offline/data off.");
      }

      // Save to local cache
      await ChatLocalStorageService.cacheMessagesLocally(
        chatId: connectionId,
        messages: messages,
      );
    } catch (e) {
      debugPrint("Finalize media message transmission error: $e");
    }
    return isActuallySent;
  }

  /// Update message localFilePath after background re-download
  Future<void> updateMessageLocalPath({
    required String connectionId,
    required String messageId,
    required String localPath,
  }) async {
    final effectiveChatId = DirectConnectionModel.canonicalize(connectionId);
    final messages = _chatMemoryCache[effectiveChatId] ??
        _chatMemoryCache[connectionId] ??
        await _getOrLoadMessages(effectiveChatId);
    final idx = messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;

    final updated = messages[idx].copyWith(localFilePath: localPath);
    messages[idx] = updated;
    _chatMemoryCache[effectiveChatId] = messages;
    _getChatController(effectiveChatId).add(List.of(messages));
    if (connectionId.isNotEmpty && connectionId != effectiveChatId) {
      _chatMemoryCache[connectionId] = messages;
      _getChatController(connectionId).add(List.of(messages));
    }
    await ChatLocalStorageService.cacheMessagesLocally(
      chatId: effectiveChatId,
      messages: messages,
    );
  }

  /// Mark an optimistic media message as failed if upload or processing fails
  Future<void> markMessageFailed(String connectionId, String messageId) async {
    final messages = _chatMemoryCache[connectionId] ?? await _getOrLoadMessages(connectionId);
    final idx = messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;

    final existing = messages[idx];
    final failedMsg = existing.copyWith(
      status: MessageDeliveryStatus.failed,
    );

    messages[idx] = failedMsg;
    _chatMemoryCache[connectionId] = messages;
    _getChatController(connectionId).add(List.of(messages));
    _updateConnectionWithLastMessage(connectionId, failedMsg);

    // Save failed status to local cache so user sees it persistently
    await ChatLocalStorageService.cacheMessagesLocally(
      chatId: connectionId,
      messages: messages,
    );
  }

  /// Update an existing optimistic message (e.g. on retry or state reset)
  Future<void> updateOptimisticMessage(String connectionId, DirectChatMessageModel updatedMsg) async {
    final messages = _chatMemoryCache[connectionId] ?? await _getOrLoadMessages(connectionId);
    final idx = messages.indexWhere((m) => m.id == updatedMsg.id);
    if (idx >= 0) {
      messages[idx] = updatedMsg;
      _chatMemoryCache[connectionId] = messages;
      _getChatController(connectionId).add(List.of(messages));
      _updateConnectionWithLastMessage(connectionId, updatedMsg);

      await ChatLocalStorageService.cacheMessagesLocally(
        chatId: connectionId,
        messages: messages,
      );
    }
  }

  /// Remove an optimistic message if upload/processing completely fails
  Future<void> removeOptimisticMessage(String connectionId, String messageId) async {
    final messages = _chatMemoryCache[connectionId] ?? [];
    messages.removeWhere((m) => m.id == messageId);
    _chatMemoryCache[connectionId] = messages;
    _getChatController(connectionId).add(List.of(messages));
  }

  /// Send Watch Party Invite in Chat
  Future<void> sendWatchPartyInvite({
    required String connectionId,
    required UserModel sender,
    required String receiverId,
    required String roomCode,
    required String videoTitle,
    required String videoUrl,
  }) async {
    await sendMessage(
      connectionId: connectionId,
      sender: sender,
      receiverId: receiverId,
      text: "🎬 Watch Party: $videoTitle (Code: $roomCode)",
      type: DirectMessageType.watchPartyInvite,
      extraData: {
        'roomCode': roomCode,
        'videoTitle': videoTitle,
        'videoUrl': videoUrl,
      },
    );
  }

  /// Send Rich Media / In-App Content Share in Chat (Instagram/Telegram style)
  Future<void> sendRichMediaShare({
    required String connectionId,
    required UserModel sender,
    required String receiverId,
    required String shareType, // 'video', 'movie', 'album', 'liveTv', 'extractedLink', 'image', 'link'
    required String title,
    required String url,
    String? thumbnailUrl,
    String? caption,
    String? duration,
    String? quality,
    String? albumId,
    String? channelName,
    String? channelLogo,
    String? streamUrl,
    String? category,
    double? price,
    int? itemCount,
    Map<String, dynamic>? extra,
  }) async {
    final Map<String, dynamic> metadata = {
      'shareType': shareType,
      'title': title,
      'url': url,
      'thumbnailUrl': thumbnailUrl ?? '',
      if (caption != null && caption.trim().isNotEmpty) 'caption': caption.trim(),
      if (duration != null && duration.isNotEmpty) 'duration': duration,
      if (quality != null && quality.isNotEmpty) 'quality': quality,
      if (albumId != null && albumId.isNotEmpty) 'albumId': albumId,
      if (channelName != null && channelName.isNotEmpty) 'channelName': channelName,
      if (channelLogo != null && channelLogo.isNotEmpty) 'channelLogo': channelLogo,
      if (streamUrl != null && streamUrl.isNotEmpty) 'streamUrl': streamUrl,
      if (category != null && category.isNotEmpty) 'category': category,
      'price': ?price,
      'itemCount': ?itemCount,
      ...?extra,
    };

    String displayEmoji = '🔗';
    if (shareType == 'video' || shareType == 'movie') {
      displayEmoji = '🎬';
    } else if (shareType == 'album') {
      displayEmoji = '📁';
    } else if (shareType == 'liveTv') {
      displayEmoji = '📺';
    } else if (shareType == 'image') {
      displayEmoji = '🖼️';
    }

    final messageText = (caption != null && caption.trim().isNotEmpty)
        ? "$displayEmoji $title\n${caption.trim()}"
        : "$displayEmoji $title";

    await sendMessage(
      connectionId: connectionId,
      sender: sender,
      receiverId: receiverId,
      text: messageText,
      type: DirectMessageType.linkShare,
      extraData: metadata,
    );
  }

  /// Send Link Share in Chat (Backwards compatible)
  Future<void> sendLinkShare({
    required String connectionId,
    required UserModel sender,
    required String receiverId,
    required String linkTitle,
    required String linkUrl,
    String? thumbnailUrl,
  }) async {
    await sendRichMediaShare(
      connectionId: connectionId,
      sender: sender,
      receiverId: receiverId,
      shareType: 'link',
      title: linkTitle,
      url: linkUrl,
      thumbnailUrl: thumbnailUrl,
    );
  }



  /// Set User Typing Status
  Future<void> setTypingStatus({
    required String connectionId,
    required String currentUserId,
    required bool isTyping,
    bool? isUser1,
  }) async {
    // Suppress typing indicator if user enabled incognito / hide online status
    if (ChatPrivacyService.instance.hideOnlineStatus && isTyping) {
      return;
    }
    final idx = _connectionsCache.indexWhere((c) => c.connectionId == connectionId);
    String targetId = '';
    if (idx >= 0) {
      targetId = _connectionsCache[idx].getOtherUserId(currentUserId);
    }
    if (targetId.isEmpty) {
      targetId = DirectConnectionModel.extractPeerId(connectionId, currentUserId);
    }
    if (targetId.isNotEmpty) {
      _relay.sendMessageStatus('user_typing', {
        'connectionId': connectionId,
        'userId': currentUserId,
        'isTyping': isTyping,
      }, targetId: targetId);
    }
  }

  /// Set User Online Status for a specific peer
  Future<void> setUserOnlineStatus({
    required String connectionId,
    required String currentUserId,
    required bool isOnline,
    bool? isUser1,
  }) async {
    final idx =
        _connectionsCache.indexWhere((c) => c.connectionId == connectionId);
    String targetId = '';
    if (idx >= 0) {
      targetId = _connectionsCache[idx].getOtherUserId(currentUserId);
    }
    if (targetId.isEmpty) {
      targetId = DirectConnectionModel.extractPeerId(connectionId, currentUserId);
    }
    if (targetId.isNotEmpty) {
      final privacy = ChatPrivacyService.instance;
      final effectiveIsOnline = isOnline && !privacy.hideOnlineStatus;
      final effectiveLastSeen = (effectiveIsOnline || privacy.hideLastSeen) ? null : DateTime.now();

      _relay.sendPresenceStatus(
        targetId: targetId,
        isOnline: effectiveIsOnline,
        lastSeen: effectiveLastSeen,
      );
    }
  }

  /// Query presence of a peer from Go Server
  void probePeerPresence(String targetId) {
    if (targetId.isNotEmpty) {
      _relay.queryPresence(targetId: targetId);
    }
  }

  /// Query presence of all peers from Go Server
  Future<void> probeAllPeersPresence(String currentUserId) async {
    await _ensureConnectionsLoaded();
    for (final conn in _connectionsCache) {
      final otherId = conn.getOtherUserId(currentUserId);
      if (otherId.isNotEmpty) {
        _relay.queryPresence(targetId: otherId);
      }
    }
  }

  /// Broadcast online/offline presence to all active friend connections
  Future<void> broadcastPresence(String currentUserId, bool isOnline) async {
    await _ensureConnectionsLoaded();
    final privacy = ChatPrivacyService.instance;
    final effectiveIsOnline = isOnline && !privacy.hideOnlineStatus;
    final effectiveLastSeen = (effectiveIsOnline || privacy.hideLastSeen) ? null : DateTime.now();

    // 1. Send server-level presence update so Go Realtime Hub immediately registers our online/offline state
    _relay.sendPresenceStatus(
      targetId: '',
      isOnline: effectiveIsOnline,
      lastSeen: effectiveLastSeen,
    );

    // 2. Targeted presence to each friend connection
    for (final conn in _connectionsCache) {
      final otherId = conn.getOtherUserId(currentUserId);
      if (otherId.isNotEmpty) {
        _relay.sendPresenceStatus(
          targetId: otherId,
          isOnline: effectiveIsOnline,
          lastSeen: effectiveLastSeen,
        );
      }
    }
  }

  /// Stream Single Active Connection
  Stream<DirectConnectionModel?> streamConnection(String connectionId) {
    return _connectionsStreamController.stream.map((list) {
      try {
        return list.firstWhere((c) => c.connectionId == connectionId);
      } catch (_) {
        return null;
      }
    });
  }

  /// Stream User's Active Connections from Local Phone Storage with Cloud Auto-Sync
  Stream<List<DirectConnectionModel>> streamUserConnections(
      String currentUserId) async* {
    await _ensureConnectionsLoaded();
    yield List.of(_connectionsCache);
    // Asynchronously sync from cloud database so new devices/reinstalls restore instantly
    if (currentUserId.isNotEmpty) {
      unawaited(syncConnectionsWithCloud(currentUserId));
    }
    yield* _connectionsStreamController.stream;
  }

  /// Stream Messages in a Chat from Local Phone Storage with Live Updates
  Stream<List<DirectChatMessageModel>> streamMessages(
      String connectionId) async* {
    final canon = DirectConnectionModel.canonicalize(connectionId);
    final initial = await _getOrLoadMessages(canon);
    yield List.of(initial.where((m) => !m.isExpired));
    yield* _getChatController(canon)
        .stream
        .map((list) => list.where((m) => !m.isExpired).toList());
  }

  /// Mark Chat as Read: Updates local state, unread counts, and transmits read receipt
  Future<bool> markAsRead(String connectionId, String currentUserId,
      {bool? isUser1}) async {
    await _ensureConnectionsLoaded();
    final matchingIndices = <int>[];
    String targetConnId = connectionId;
    String otherUserId = '';
    final canonicalConnId = DirectConnectionModel.canonicalize(connectionId);
    final extractedPeer = currentUserId.isNotEmpty
        ? DirectConnectionModel.extractPeerId(connectionId, currentUserId)
        : '';

    for (int i = 0; i < _connectionsCache.length; i++) {
      final c = _connectionsCache[i];
      final cCanon = (c.user1Id.isNotEmpty && c.user2Id.isNotEmpty)
          ? DirectConnectionModel.getCanonicalId(c.user1Id, c.user2Id)
          : DirectConnectionModel.canonicalize(c.connectionId);
      final cOther = currentUserId.isNotEmpty ? c.getOtherUserId(currentUserId) : '';
      if (c.connectionId == connectionId ||
          c.connectionId == canonicalConnId ||
          cCanon == connectionId ||
          cCanon == canonicalConnId ||
          c.user1Id == connectionId ||
          c.user2Id == connectionId ||
          (cOther.isNotEmpty &&
              (cOther == connectionId ||
                  cOther == extractedPeer ||
                  connectionId.contains(cOther)))) {
        matchingIndices.add(i);
        targetConnId = c.connectionId;
        if (otherUserId.isEmpty && cOther.isNotEmpty) {
          otherUserId = cOther;
        }
      }
    }

    if (otherUserId.isEmpty && extractedPeer.isNotEmpty) {
      otherUserId = extractedPeer;
    }

    bool hadUnread = false;
    for (final i in matchingIndices) {
      final conn = _connectionsCache[i];
      final user1Match = isUser1 == true || (currentUserId.isNotEmpty && conn.user1Id == currentUserId);
      final user2Match = isUser1 == false || (currentUserId.isNotEmpty && conn.user2Id == currentUserId);

      int newUnread1 = conn.unreadCountUser1;
      int newUnread2 = conn.unreadCountUser2;

      if (user1Match) {
        if (conn.unreadCountUser1 > 0) hadUnread = true;
        newUnread1 = 0;
      }
      if (user2Match) {
        if (conn.unreadCountUser2 > 0) hadUnread = true;
        newUnread2 = 0;
      }
      if (!user1Match && !user2Match) {
        if (conn.getUnreadCount(currentUserId) > 0) hadUnread = true;
        newUnread1 = 0;
        newUnread2 = 0;
      }

      _connectionsCache[i] = conn.copyWith(
        unreadCountUser1: newUnread1,
        unreadCountUser2: newUnread2,
      );
    }

    // Collect all candidate chat IDs where messages might be cached
    final chatIdsToUpdate = <String>{
      targetConnId,
      connectionId,
      canonicalConnId,
      if (otherUserId.isNotEmpty && currentUserId.isNotEmpty)
        DirectConnectionModel.getCanonicalId(currentUserId, otherUserId),
    }..removeWhere((id) => id.isEmpty);

    bool msgChanged = false;
    final readIds = <String>[];

    for (final cId in chatIdsToUpdate) {
      final messages = await _getOrLoadMessages(cId);
      bool thisChatChanged = false;

      for (int i = 0; i < messages.length; i++) {
        final m = messages[i];
        final isIncoming = (currentUserId.isNotEmpty && m.senderId != currentUserId) ||
            (m.receiverId == currentUserId) ||
            (otherUserId.isNotEmpty && m.senderId == otherUserId);

        if (isIncoming && m.status != MessageDeliveryStatus.read && !m.isDeleted) {
          messages[i] = m.copyWith(
            status: MessageDeliveryStatus.read,
            readAt: DateTime.now(),
          );
          readIds.add(m.id);
          thisChatChanged = true;
          msgChanged = true;
        }
      }

      if (thisChatChanged) {
        _chatMemoryCache[cId] = messages;
        _getChatController(cId).add(List.of(messages));
        unawaited(ChatLocalStorageService.cacheMessagesLocally(
          chatId: cId,
          messages: messages,
        ));
      }
    }

    if (matchingIndices.isNotEmpty || hadUnread || msgChanged) {
      await ChatLocalStorageService.cacheConnectionsLocally(_connectionsCache);
      _connectionsStreamController.add(List.of(_connectionsCache));
    }

    // Notify peer over WebSocket that all messages in this chat are read
    if (otherUserId.isNotEmpty && currentUserId.isNotEmpty) {
      _relay.sendMessageStatus('message_read', {
        'chatId': targetConnId,
        'connectionId': targetConnId,
        'readBy': currentUserId,
        'status': 'read',
      }, targetId: otherUserId);
    }

    // Persist read status in Cloudflare D1 cloud database (turns tick green even if peer was offline)
    if (readIds.isNotEmpty) {
      unawaited(CloudflareDbService.instance.markMessagesRead(
        readIds,
        chatId: targetConnId,
        readBy: currentUserId,
      ));
    }

    if (currentUserId.isNotEmpty && (hadUnread || msgChanged || matchingIndices.isNotEmpty)) {
      unawaited(_backupConnectionsToCloud(currentUserId));
    }

    // Clear any active notifications for all candidate chat IDs
    for (final cId in chatIdsToUpdate) {
      unawaited(AppNotificationService.clearChatNotification(cId));
    }

    // Also update seed service if applicable
    ChatSeedService.instance.markAsRead(connectionId);
    if (targetConnId != connectionId) {
      ChatSeedService.instance.markAsRead(targetConnId);
    }

    return true;
  }

  /// Set Disappearing Messages Timer (0 = Off, 24 = 24h, 168 = 7d, 2160 = 90d)
  Future<void> setDisappearingTimer({
    required String connectionId,
    required int timerHours,
  }) async {
    await _ensureConnectionsLoaded();
    final idx = _connectionsCache.indexWhere((c) =>
        c.connectionId == connectionId ||
        DirectConnectionModel.getCanonicalId(c.user1Id, c.user2Id) == connectionId);
    if (idx >= 0) {
      final conn = _connectionsCache[idx];
      _connectionsCache[idx] = conn.copyWith(disappearingTimerHours: timerHours);
      await ChatLocalStorageService.cacheConnectionsLocally(_connectionsCache);
      _connectionsStreamController.add(List.of(_connectionsCache));

      final myUid = _relay.currentUser?.uid ?? '';
      final otherUserId = conn.getOtherUserId(myUid);

      // Systematic system notice in chat for sender
      final durationStr = timerHours == 0
          ? "off"
          : (timerHours == 24 ? "24 hours" : (timerHours == 168 ? "7 days" : (timerHours == 2160 ? "90 days" : "$timerHours hours")));
      final noticeText = timerHours == 0
          ? "⏱️ You turned off disappearing messages"
          : "⏱️ You set messages to disappear after $durationStr";

      final sysNotice = DirectChatMessageModel(
        id: generateMessageId('sys'),
        chatId: conn.connectionId,
        senderId: myUid,
        senderName: "You",
        receiverId: otherUserId,
        text: noticeText,
        type: DirectMessageType.systemNotice,
        timestamp: DateTime.now(),
        status: MessageDeliveryStatus.read,
      );
      final currentMsgs = await _getOrLoadMessages(conn.connectionId);
      currentMsgs.add(sysNotice);
      _chatMemoryCache[conn.connectionId] = currentMsgs;
      _getChatController(conn.connectionId).add(List.of(currentMsgs));
      unawaited(ChatLocalStorageService.cacheMessagesLocally(
        chatId: conn.connectionId,
        messages: currentMsgs,
      ));

      if (otherUserId.isNotEmpty) {
        _relay.sendMessageStatus('disappearing_timer', {
          'connectionId': connectionId,
          'senderId': myUid,
          'timerHours': timerHours,
        }, targetId: otherUserId);
      }
    }
  }

  /// Toggle emoji reaction on a message
  Future<void> toggleReaction({
    required String connectionId,
    required String messageId,
    required String userId,
    required String emoji,
  }) async {
    final messages = await _getOrLoadMessages(connectionId);
    final idx = messages.indexWhere((m) => m.id == messageId);
    if (idx >= 0) {
      final existingMap = Map<String, String>.from(messages[idx].reactions);
      if (existingMap[userId] == emoji) {
        existingMap.remove(userId);
      } else {
        existingMap[userId] = emoji;
      }
      messages[idx] = messages[idx].copyWith(reactions: existingMap);
      _chatMemoryCache[connectionId] = messages;
      await ChatLocalStorageService.cacheMessagesLocally(
        chatId: connectionId,
        messages: messages,
      );
      _getChatController(connectionId).add(List.of(messages));

      // Broadcast reaction to peer
      final connIdx = _connectionsCache.indexWhere((c) =>
          c.connectionId == connectionId ||
          DirectConnectionModel.getCanonicalId(c.user1Id, c.user2Id) == connectionId);
      if (connIdx >= 0) {
        final otherUserId = _connectionsCache[connIdx].getOtherUserId(userId);
        if (otherUserId.isNotEmpty) {
          _relay.sendMessageStatus('toggle_reaction', {
            'connectionId': connectionId,
            'messageId': messageId,
            'userId': userId,
            'emoji': emoji,
          }, targetId: otherUserId);
        }
      }
    }
  }

  /// 🗑️ Delete message for everyone (WhatsApp style - within 48h window)
  Future<void> deleteMessageForEveryone({
    required String connectionId,
    required String messageId,
  }) async {
    final messages = await _getOrLoadMessages(connectionId);
    final idx = messages.indexWhere((m) => m.id == messageId);
    if (idx >= 0) {
      final msg = messages[idx];
      final myUid = _relay.currentUser?.uid ?? '';

      // Guard: Only original sender can delete for everyone
      if (myUid.isNotEmpty && msg.senderId.isNotEmpty && msg.senderId != myUid) {
        debugPrint("Cannot delete for everyone: Only the sender can delete for everyone");
        return;
      }

      // Enforce 48-hour WhatsApp-like limit
      if (DateTime.now().difference(msg.timestamp) > deleteForEveryoneLimit) {
        debugPrint("Cannot delete for everyone: Message is older than 48 hours");
        return;
      }

      messages[idx] = messages[idx].copyWith(
        isDeleted: true,
        text: "🚫 This message was deleted",
        mediaUrl: null,
      );
      _chatMemoryCache[connectionId] = messages;
      await ChatLocalStorageService.cacheMessagesLocally(
        chatId: connectionId,
        messages: messages,
      );
      _getChatController(connectionId).add(List.of(messages));

      // Update connection preview if this was the last message
      await _ensureConnectionsLoaded();
      final connIdx = _connectionsCache.indexWhere((c) =>
          c.connectionId == connectionId ||
          DirectConnectionModel.getCanonicalId(c.user1Id, c.user2Id) == connectionId ||
          c.getOtherUserId(myUid) == msg.recipientId ||
          c.getOtherUserId(myUid) == msg.receiverId);

      String targetPeer = '';
      if (connIdx >= 0) {
        if (messages.isNotEmpty && messages.last.id == messageId) {
          _connectionsCache[connIdx] = _connectionsCache[connIdx].copyWith(
            lastMessage: "🚫 This message was deleted",
          );
          await ChatLocalStorageService.cacheConnectionsLocally(_connectionsCache);
          _connectionsStreamController.add(List.of(_connectionsCache));
        }

        final otherUserId = _connectionsCache[connIdx].getOtherUserId(myUid);
        targetPeer = otherUserId.isNotEmpty
            ? otherUserId
            : (msg.recipientId.isNotEmpty && msg.recipientId != myUid
                ? msg.recipientId
                : msg.receiverId);
      } else {
        targetPeer = (msg.recipientId.isNotEmpty && msg.recipientId != myUid)
            ? msg.recipientId
            : msg.receiverId;
      }

      // 1. Broadcast delete to peer over Go WebSocket (handles online peer + server offline queue)
      if (targetPeer.isNotEmpty) {
        _relay.sendMessageStatus('delete_message', {
          'connectionId': connectionId,
          'chatId': connectionId,
          'messageId': messageId,
          'senderId': myUid.isNotEmpty ? myUid : msg.senderId,
          'recipientId': targetPeer,
          'deleteType': 'everyone',
        }, targetId: targetPeer);
      }

      // 2. ☁️ Persist deletion to Cloudflare D1 (handles peer offline sync when opening app)
      unawaited(CloudflareDbService.instance.deleteMessageCloud(
        messageId: messageId,
        chatId: connectionId,
        senderId: myUid.isNotEmpty ? myUid : msg.senderId,
        deleteType: 'everyone',
      ));
    }
  }

  /// ⏱️ Record first opened timestamp and timer expiry for timed ephemeral messages
  Future<void> recordEphemeralFirstOpened({
    required String connectionId,
    required String messageId,
    required DateTime expiresAt,
  }) async {
    setEphemeralExpiry(messageId, expiresAt);
    final effectiveChatId = DirectConnectionModel.canonicalize(connectionId);
    List<DirectChatMessageModel> messages = _chatMemoryCache[effectiveChatId] ??
        _chatMemoryCache[connectionId] ??
        await _getOrLoadMessages(effectiveChatId);

    int idx = messages.indexWhere((m) => m.id == messageId);
    if (idx < 0 && connectionId != effectiveChatId) {
      final alt = _chatMemoryCache[connectionId] ?? await _getOrLoadMessages(connectionId);
      idx = alt.indexWhere((m) => m.id == messageId);
      if (idx >= 0) {
        messages = alt;
      }
    }
    if (idx < 0) return;

    final existing = messages[idx];
    final updatedExtra = Map<String, dynamic>.from(existing.extraData ?? {});
    if (updatedExtra['firstOpenedAt'] != null) return; // already recorded

    updatedExtra['firstOpenedAt'] = DateTime.now().toIso8601String();
    updatedExtra['timerExpiresAt'] = expiresAt.toIso8601String();

    messages[idx] = existing.copyWith(extraData: updatedExtra);
    _chatMemoryCache[effectiveChatId] = messages;
    _getChatController(effectiveChatId).add(List.of(messages));
    if (connectionId.isNotEmpty && connectionId != effectiveChatId) {
      _chatMemoryCache[connectionId] = messages;
      _getChatController(connectionId).add(List.of(messages));
    }

    await ChatLocalStorageService.cacheMessagesLocally(
      chatId: effectiveChatId,
      messages: messages,
    );
    if (connectionId.isNotEmpty && connectionId != effectiveChatId) {
      await ChatLocalStorageService.cacheMessagesLocally(
        chatId: connectionId,
        messages: messages,
      );
    }
  }

  /// 👁️ Ephemeral / View Once Consumed (auto closes & prevents re-viewing)
  Future<void> consumeEphemeralMessage({
    required String connectionId,
    required String messageId,
  }) async {
    setEphemeralConsumed(messageId);
    final effectiveChatId = DirectConnectionModel.canonicalize(connectionId);
    List<DirectChatMessageModel> messages = _chatMemoryCache[effectiveChatId] ??
        _chatMemoryCache[connectionId] ??
        await _getOrLoadMessages(effectiveChatId);

    int idx = messages.indexWhere((m) => m.id == messageId);
    if (idx < 0 && connectionId != effectiveChatId) {
      final alt = _chatMemoryCache[connectionId] ?? await _getOrLoadMessages(connectionId);
      idx = alt.indexWhere((m) => m.id == messageId);
      if (idx >= 0) {
        messages = alt;
      }
    }
    if (idx < 0) return;

    final existing = messages[idx];
    final updatedExtra = Map<String, dynamic>.from(existing.extraData ?? {});
    if (updatedExtra['isConsumed'] == true) return; // already consumed

    updatedExtra['isConsumed'] = true;
    updatedExtra['consumedAt'] = DateTime.now().toIso8601String();

    final consumedMsg = existing.copyWith(
      mediaUrl: null,
      localFilePath: null,
      extraData: updatedExtra,
    );

    messages[idx] = consumedMsg;
    _chatMemoryCache[effectiveChatId] = messages;
    _getChatController(effectiveChatId).add(List.of(messages));
    if (connectionId.isNotEmpty && connectionId != effectiveChatId) {
      _chatMemoryCache[connectionId] = messages;
      _getChatController(connectionId).add(List.of(messages));
    }

    await ChatLocalStorageService.cacheMessagesLocally(
      chatId: effectiveChatId,
      messages: messages,
    );
    if (connectionId.isNotEmpty && connectionId != effectiveChatId) {
      await ChatLocalStorageService.cacheMessagesLocally(
        chatId: connectionId,
        messages: messages,
      );
    }

    // Relay consumption event to peer
    final myUid = _relay.currentUser?.uid ?? '';
    final targetPeer = (existing.recipientId.isNotEmpty && existing.recipientId != myUid)
        ? existing.recipientId
        : (existing.senderId != myUid ? existing.senderId : existing.receiverId);

    if (targetPeer.isNotEmpty) {
      _relay.sendMessageStatus('consume_ephemeral', {
        'connectionId': effectiveChatId,
        'chatId': effectiveChatId,
        'messageId': messageId,
        'senderId': myUid,
      }, targetId: targetPeer);
    }

    // 🔒 Persist consumed state to Cloudflare D1 so it survives app restarts.
    unawaited(CloudflareDbService.instance.markViewOnceConsumed(
      messageId: messageId,
      chatId: effectiveChatId,
    ));
  }

  /// 🗑️ Delete message for me only (WhatsApp style)
  Future<void> deleteMessageForMe({
    required String connectionId,
    required String messageId,
  }) async {
    final messages = await _getOrLoadMessages(connectionId);
    final idx = messages.indexWhere((m) => m.id == messageId);
    if (idx >= 0) {
      messages.removeAt(idx);
      _chatMemoryCache[connectionId] = messages;
      await ChatLocalStorageService.cacheMessagesLocally(
        chatId: connectionId,
        messages: messages,
      );
      _getChatController(connectionId).add(List.of(messages));

      // Update connection preview if needed
      final connIdx = _connectionsCache.indexWhere((c) =>
          c.connectionId == connectionId ||
          DirectConnectionModel.getCanonicalId(c.user1Id, c.user2Id) == connectionId);
      if (connIdx >= 0) {
        final lastMsg = messages.isNotEmpty ? messages.last.text : '';
        final lastTime = messages.isNotEmpty ? messages.last.timestamp : DateTime.now();
        _connectionsCache[connIdx] = _connectionsCache[connIdx].copyWith(
          lastMessage: lastMsg,
          lastMessageTime: lastTime,
        );
        await ChatLocalStorageService.cacheConnectionsLocally(_connectionsCache);
        _connectionsStreamController.add(List.of(_connectionsCache));
      }
    }
  }

  /// Compatibility alias for deleteMessage (defaults to delete for everyone)
  Future<void> deleteMessage({
    required String connectionId,
    required String messageId,
  }) =>
      deleteMessageForEveryone(
          connectionId: connectionId, messageId: messageId);

  /// Quick Reply directly from Android System Notification (Inline Action)
  static Future<bool> sendQuickReplyFromNotification({
    required String connectionId,
    required String replyText,
    String? targetUserId,
  }) async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.reload();

      // Ensure Cloudflare Auth session and JWT are restored in background isolate
      UserModel? sender = await CloudflareAuthService.instance.restoreSession();

      final relay = GoRelayService.instance;
      sender ??= relay.currentUser;

      if (sender == null) {
        final rawUser = sp.getString('cf_auth_user_data');
        if (rawUser != null && rawUser.isNotEmpty) {
          try {
            final data = jsonDecode(rawUser) as Map<String, dynamic>;
            sender = UserModel(
              uid: data['uid'] ?? 'guest',
              email: data['email'] ?? '',
              displayName: data['displayName'] ?? 'User',
              photoUrl: data['photoUrl'] ?? '',
              createdAt: DateTime.now(),
            );
          } catch (_) {}
        }

        if (sender == null) {
          final savedUid = sp.getString('auth_guest_device_uid') ??
              sp.getString('auth_guest_uid') ??
              'guest_android';
          final savedName = sp.getString('auth_custom_name') ?? 'Me';
          final savedPhoto = sp.getString('auth_custom_photo') ?? '';
          sender = UserModel(
            uid: savedUid,
            email: 'user@linkstream.app',
            displayName: savedName,
            photoUrl: savedPhoto,
            createdAt: DateTime.now(),
          );
        }
      }

      UserModel activeSender = sender;
      final customName = sp.getString('auth_custom_name');
      final customPhoto = sp.getString('auth_custom_photo');
      if (customName != null && customName.isNotEmpty) {
        activeSender = activeSender.copyWith(displayName: customName);
      }
      if (customPhoto != null && customPhoto.isNotEmpty) {
        activeSender = activeSender.copyWith(photoUrl: customPhoto);
      }

      // 2. Robust 4-layer receiver resolution
      String receiverId = targetUserId ?? '';
      if (receiverId.isEmpty || receiverId == activeSender.uid) {
        if (connectionId.isNotEmpty) {
          receiverId = DirectConnectionModel.extractPeerId(connectionId, activeSender.uid);
        }
      }

      if (receiverId.isEmpty || receiverId == activeSender.uid) {
        try {
          final conns = await ChatLocalStorageService.loadLocalCachedConnections();
          for (final c in conns) {
            if (c.connectionId == connectionId ||
                DirectConnectionModel.getCanonicalId(c.user1Id, c.user2Id) == connectionId) {
              receiverId = c.getOtherUserId(activeSender.uid);
              break;
            }
          }
        } catch (_) {}
      }

      if (receiverId.isEmpty || receiverId == activeSender.uid) {
        if (connectionId.isNotEmpty) {
          final peer = DirectConnectionModel.extractPeerId(connectionId, activeSender.uid);
          if (peer.isNotEmpty && peer != activeSender.uid) {
            receiverId = peer;
          }
        }
      }

      if (receiverId.isEmpty || receiverId == activeSender.uid) {
        try {
          final recentMsgs = await ChatLocalStorageService.loadLocalCachedMessages(connectionId);
          for (final m in recentMsgs.reversed) {
            if (m.senderId.isNotEmpty && m.senderId != activeSender.uid) {
              receiverId = m.senderId;
              break;
            } else if (m.receiverId.isNotEmpty && m.receiverId != activeSender.uid) {
              receiverId = m.receiverId;
              break;
            }
          }
        } catch (_) {}
      }

      if (receiverId.isEmpty) {
        debugPrint("❌ sendQuickReplyFromNotification: Cannot resolve recipient ID for chat: $connectionId");
        return false;
      }

      // Always use canonical format (${minUid}_${maxUid}) for rock-solid encryption and routing
      final canonicalChatId = DirectConnectionModel.getCanonicalId(activeSender.uid, receiverId);

      final msgId = "${activeSender.uid}_${DateTime.now().millisecondsSinceEpoch}_reply";
      final encryptedText = ChatEncryptionService.encryptText(replyText, canonicalChatId);

      final replyMsg = DirectChatMessageModel(
        id: msgId,
        chatId: canonicalChatId,
        senderId: activeSender.uid,
        senderName: activeSender.displayName,
        senderPhoto: activeSender.photoUrl,
        receiverId: receiverId,
        text: encryptedText,
        type: DirectMessageType.text,
        status: MessageDeliveryStatus.sending,
        timestamp: DateTime.now(),
      );

      final cloudMsgPayload = {
        'id': replyMsg.id,
        'chatId': canonicalChatId,
        'senderId': replyMsg.senderId,
        'senderName': replyMsg.senderName,
        'senderPhoto': replyMsg.senderPhoto,
        'recipientId': receiverId,
        'receiverId': receiverId,
        'text': replyMsg.text,
        'previewText': replyText,
        'type': replyMsg.type.name,
        'mediaUrl': replyMsg.mediaUrl,
        'mediaDurationSeconds': 0,
        'fileSizeBytes': 0,
        'replyToMessageId': null,
        'replyToText': null,
        'replyToSenderName': null,
        'extraData': null,
        'status': 'sent',
        'timestamp': replyMsg.createdAt.millisecondsSinceEpoch,
      };

      // 1. INSTANT LOCAL PERSISTENCE & IN-MEMORY CACHE UPDATE (0ms Optimistic UI)
      final localClearMsg = replyMsg.copyWith(text: replyText, status: MessageDeliveryStatus.sent);
      try {
        final existingMsgs = await ChatLocalStorageService.loadLocalCachedMessages(canonicalChatId);
        if (!existingMsgs.any((m) => m.id == localClearMsg.id)) {
          existingMsgs.add(localClearMsg);
          await ChatLocalStorageService.cacheMessagesLocally(
            chatId: canonicalChatId,
            messages: existingMsgs,
          );
        }

        if (connectionId.isNotEmpty && connectionId != canonicalChatId) {
          final conExisting = await ChatLocalStorageService.loadLocalCachedMessages(connectionId);
          if (!conExisting.any((m) => m.id == localClearMsg.id)) {
            conExisting.add(localClearMsg);
            await ChatLocalStorageService.cacheMessagesLocally(
              chatId: connectionId,
              messages: conExisting,
            );
          }
        }

        // Journal quick reply to SharedPreferences so any isolate/screen can immediately pick it up
        await journalQuickReply(canonicalChatId, localClearMsg);

        final conns = await ChatLocalStorageService.loadLocalCachedConnections();
        final idx = conns.indexWhere((c) =>
            c.connectionId == canonicalChatId ||
            c.connectionId == connectionId ||
            DirectConnectionModel.getCanonicalId(c.user1Id, c.user2Id) == canonicalChatId);
        if (idx >= 0) {
          conns[idx] = conns[idx].copyWith(
            lastMessage: replyText,
            lastMessageType: 'text',
            lastMessageSenderId: activeSender.uid,
            lastMessageTime: DateTime.now(),
          );
          await ChatLocalStorageService.cacheConnectionsLocally(conns);
        }

        // Update in-memory singleton cache and controller if active
        for (final k in [canonicalChatId, connectionId]) {
          if (k.isNotEmpty) {
            final memList = instance._chatMemoryCache[k] ?? [];
            if (!memList.any((m) => m.id == localClearMsg.id)) {
              memList.add(localClearMsg);
              instance._chatMemoryCache[k] = memList;
            }
            if (instance._chatStreamControllers.containsKey(k)) {
              instance._getChatController(k).add(List.of(instance._chatMemoryCache[k]!));
            }
          }
        }
        unawaited(instance._updateConnectionWithLastMessage(canonicalChatId, localClearMsg));

        // Transmit live to main UI isolate if active
        try {
          final sendPort = IsolateNameServer.lookupPortByName(_mainIsolatePortName);
          if (sendPort != null) {
            sendPort.send({
              'action': 'new_quick_reply',
              'chatId': canonicalChatId,
              'connectionId': connectionId,
              'message': localClearMsg.toMap(),
            });
          }
        } catch (e) {
          debugPrint("sendQuickReplyFromNotification sendPort error: $e");
        }
      } catch (e) {
        debugPrint("Error saving local quick reply: $e");
      }

      // 2. MARK ALL PREVIOUS INCOMING MESSAGES AS READ (Double Green Tick for peer)
      try {
        await instance.markAsRead(canonicalChatId, activeSender.uid);
      } catch (_) {}

      // 3. FAST DUAL TRANSMISSION (AWAITED): Cloudflare D1 Serverless + Go WebSocket Relay
      bool cloudSuccess = false;
      try {
        cloudSuccess = await CloudflareDbService.instance
            .sendDirectMessageCloud(cloudMsgPayload)
            .timeout(const Duration(seconds: 8));
      } catch (e) {
        debugPrint("sendDirectMessageCloud error: $e");
      }

      bool relaySent = false;
      try {
        if (relay.isConnected) {
          relay.sendChatMessage(replyMsg);
          relaySent = true;
        } else {
          unawaited(relay.connect(activeSender).then((_) {
            if (relay.isConnected) {
              relay.sendChatMessage(replyMsg);
            }
          }).catchError((_) {}));
        }
      } catch (_) {}

      debugPrint("✅ Quick Reply dispatched: cloudSuccess=$cloudSuccess, relaySent=$relaySent, text: $replyText");
      return cloudSuccess || relaySent;
    } catch (e) {
      debugPrint("❌ sendQuickReplyFromNotification error: $e");
      return false;
    }
  }

  /// Mark chat messages as read from notification action
  static Future<void> markChatAsReadFromNotification(String connectionId) async {
    try {
      final relay = GoRelayService.instance;
      String? myUid = relay.currentUser?.uid;
      if (myUid == null) {
        final sp = await SharedPreferences.getInstance();
        final rawUser = sp.getString('cf_auth_user_data');
        if (rawUser != null && rawUser.isNotEmpty) {
          try {
            final data = jsonDecode(rawUser) as Map<String, dynamic>;
            myUid = data['uid']?.toString();
          } catch (_) {}
        }
        myUid ??= sp.getString('auth_guest_device_uid');
      }
      if (myUid != null && myUid.isNotEmpty) {
        await instance.markAsRead(connectionId, myUid);
      }
    } catch (e) {
      debugPrint("markChatAsReadFromNotification error: $e");
    }
  }

  /// Clear chat history locally and in memory
  Future<void> clearChatHistory(String connectionId) async {
    _chatMemoryCache[connectionId] = [];
    if (_chatStreamControllers.containsKey(connectionId)) {
      _chatStreamControllers[connectionId]!.add([]);
    }
    await ChatLocalStorageService.clearChatMessagesLocally(connectionId);

    // Also update connection preview in cache
    final idx = _connectionsCache.indexWhere((c) => c.connectionId == connectionId);
    if (idx >= 0) {
      _connectionsCache[idx] = _connectionsCache[idx].copyWith(
        lastMessage: '',
        lastMessageType: 'text',
        lastMessageTime: DateTime.now(),
      );
      _connectionsStreamController.add(List.of(_connectionsCache));
      await ChatLocalStorageService.cacheConnectionsLocally(_connectionsCache);
      final myUid = _relay.currentUser?.uid ?? '';
      if (myUid.isNotEmpty) {
        unawaited(_backupConnectionsToCloud(myUid));
      }
    }
  }

  /// Delete chat connection and all its history locally
  Future<void> deleteChatConnection(String connectionId) async {
    _chatMemoryCache.remove(connectionId);
    if (_chatStreamControllers.containsKey(connectionId)) {
      _chatStreamControllers[connectionId]!.add([]);
    }
    await ChatLocalStorageService.deleteConnectionLocally(connectionId);
    _connectionsCache.removeWhere((c) => c.connectionId == connectionId);
    _connectionsStreamController.add(List.of(_connectionsCache));
    await ChatLocalStorageService.cacheConnectionsLocally(_connectionsCache);
    final myUid = _relay.currentUser?.uid ?? '';
    if (myUid.isNotEmpty) {
      unawaited(_backupConnectionsToCloud(myUid));
    }
  }

  /// 🚀 Outbox Auto-Delivery Worker:
  /// Automatically scans and resends any pending/failed messages when network restores
  Future<void> syncPendingOutboxMessages({String? specificChatId}) async {
    if (_isSyncingOutbox) return;
    if (!_relay.isConnected || _relay.currentUser == null) return;
    final myUid = _relay.currentUser?.uid ?? '';
    if (myUid.isEmpty) return;

    _isSyncingOutbox = true;
    try {
      await _ensureConnectionsLoaded();

      final targetChatIds = <String>{};
      if (specificChatId != null && specificChatId.isNotEmpty) {
        targetChatIds.add(specificChatId);
      } else {
        targetChatIds.addAll(_chatMemoryCache.keys);
        for (final conn in _connectionsCache) {
          targetChatIds.add(conn.connectionId);
        }
      }

      for (final chatId in targetChatIds) {
        final messages = await _getOrLoadMessages(chatId);
        bool hasUpdatedAny = false;

        for (int i = 0; i < messages.length; i++) {
          final msg = messages[i];
          if (msg.senderId == myUid && msg.status == MessageDeliveryStatus.sending) {
            final isMedia = msg.type == DirectMessageType.image ||
                msg.type == DirectMessageType.video ||
                msg.type == DirectMessageType.audio;
            if (isMedia && (msg.mediaUrl == null || msg.mediaUrl!.isEmpty)) {
              // Still actively uploading to R2 in background pipeline; finalizeMediaMessage will send when ready
              continue;
            }
            try {
              final encryptedText = ChatEncryptionService.encryptText(msg.text, chatId);
              final outgoingWireMsg = msg.copyWith(
                text: encryptedText,
                status: MessageDeliveryStatus.sent,
              );
              _relay.sendChatMessage(outgoingWireMsg);
              // Also persist to Cloudflare D1 and trigger FCM notification for receiver
              final cloudMsgPayload = {
                'id': outgoingWireMsg.id,
                'chatId': outgoingWireMsg.chatId,
                'senderId': outgoingWireMsg.senderId,
                'senderName': outgoingWireMsg.senderName,
                'senderPhoto': outgoingWireMsg.senderPhoto,
                'recipientId': outgoingWireMsg.recipientId,
                'text': outgoingWireMsg.text,
                'previewText': msg.text,
                'type': outgoingWireMsg.type.name,
                'mediaUrl': outgoingWireMsg.mediaUrl,
                'expiresAt': outgoingWireMsg.expiresAt?.millisecondsSinceEpoch,
                'mediaDurationSeconds': outgoingWireMsg.mediaDurationSeconds ?? 0,
                'fileSizeBytes': outgoingWireMsg.fileSizeBytes ?? 0,
                'fileHash': outgoingWireMsg.fileHash,
                'replyToMessageId': outgoingWireMsg.replyToMessageId,
                'replyToText': outgoingWireMsg.replyToText,
                'replyToSenderName': outgoingWireMsg.replyToSenderName,
                'extraData': outgoingWireMsg.extraData,
                'status': 'sent',
                'timestamp': outgoingWireMsg.createdAt.millisecondsSinceEpoch,
              };
              unawaited(CloudflareDbService.instance.sendDirectMessageCloud(cloudMsgPayload));

              messages[i] = msg.copyWith(status: MessageDeliveryStatus.sent);
              hasUpdatedAny = true;
            } catch (e) {
              debugPrint("Failed to resend outbox message ${msg.id}: $e");
            }
          }
        }

        if (hasUpdatedAny) {
          _chatMemoryCache[chatId] = messages;
          await ChatLocalStorageService.cacheMessagesLocally(
            chatId: chatId,
            messages: messages,
          );
          _getChatController(chatId).add(List.of(messages));
        }
      }
    } catch (e) {
      debugPrint("syncPendingOutboxMessages error: $e");
    } finally {
      _isSyncingOutbox = false;
    }
  }

  /// Update current user's profile across all local cached connections and notify streams
  Future<void> updateMyProfileInConnections({
    required String userId,
    String? newName,
    String? newPhoto,
  }) async {
    if (userId.isEmpty) return;
    await _ensureConnectionsLoaded();
    bool changed = false;

    for (int i = 0; i < _connectionsCache.length; i++) {
      final c = _connectionsCache[i];
      if (c.user1Id == userId) {
        _connectionsCache[i] = c.copyWith(
          user1Name: (newName != null && newName.isNotEmpty) ? newName : c.user1Name,
          user1Photo: newPhoto ?? c.user1Photo,
        );
        changed = true;
      } else if (c.user2Id == userId) {
        _connectionsCache[i] = c.copyWith(
          user2Name: (newName != null && newName.isNotEmpty) ? newName : c.user2Name,
          user2Photo: newPhoto ?? c.user2Photo,
        );
        changed = true;
      }
    }

    // Also update in-memory message sender photos for this user
    for (final entry in _chatMemoryCache.entries) {
      bool msgChanged = false;
      final msgs = entry.value;
      for (int i = 0; i < msgs.length; i++) {
        if (msgs[i].senderId == userId) {
          msgs[i] = msgs[i].copyWith(
            senderName: (newName != null && newName.isNotEmpty) ? newName : msgs[i].senderName,
            senderPhoto: newPhoto ?? msgs[i].senderPhoto,
          );
          msgChanged = true;
        }
      }
      if (msgChanged) {
        _getChatController(entry.key).add(List.of(msgs));
      }
    }

    if (changed) {
      await ChatLocalStorageService.cacheConnectionsLocally(_connectionsCache);
      _connectionsStreamController.add(List.of(_connectionsCache));
    }
  }

  /// Broadcast profile update to all connected clients over WebSocket
  void broadcastProfileUpdate({
    required String userId,
    String? newName,
    String? newPhoto,
  }) {
    _relay.broadcastProfileUpdate(
      userId: userId,
      displayName: newName,
      photoUrl: newPhoto,
    );
  }

  void dispose() {
    _relay.isConnectedNotifier.removeListener(_onRelayConnectionChange);
    _outboxTimer?.cancel();
    _disappearingPurgeTimer?.cancel();
    _incomingMessagesSub?.cancel();
    _offlineMessagesSub?.cancel();
    _messageStatusSub?.cancel();
    _presenceSub?.cancel();
    for (final timer in _typingTimers.values) {
      timer.cancel();
    }
    _typingTimers.clear();
    for (final timer in _presenceOfflineTimers.values) {
      timer.cancel();
    }
    _presenceOfflineTimers.clear();
    _connectionsStreamController.close();
    for (final ctrl in _chatStreamControllers.values) {
      ctrl.close();
    }
  }

  void _startDisappearingMessagePurgeWorker() {
    _disappearingPurgeTimer?.cancel();
    _disappearingPurgeTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      unawaited(purgeExpiredMessages());
    });
  }

  /// Systematically purges expired disappearing messages from in-memory cache, notifies UI streams, and updates disk
  Future<void> purgeExpiredMessages({String? specificChatId}) async {
    final chatKeys = specificChatId != null ? [specificChatId] : List<String>.from(_chatMemoryCache.keys);
    for (final chatId in chatKeys) {
      final msgs = _chatMemoryCache[chatId];
      if (msgs == null || msgs.isEmpty) continue;
      final beforeCount = msgs.length;
      msgs.removeWhere((m) => m.isExpired);
      if (msgs.length != beforeCount) {
        _chatMemoryCache[chatId] = msgs;
        _getChatController(chatId).add(List.of(msgs));
        unawaited(ChatLocalStorageService.cacheMessagesLocally(
          chatId: chatId,
          messages: msgs,
        ));
      }
    }
  }
}
