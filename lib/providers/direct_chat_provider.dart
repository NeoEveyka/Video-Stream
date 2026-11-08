import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_model.dart';
import '../models/direct_chat_message_model.dart';
import '../models/direct_connection_model.dart';
import '../models/blocked_user_model.dart';
import '../models/sticker_pack_model.dart';
import '../services/sticker_service.dart';
import '../services/direct_chat_service.dart';
import '../services/chat_local_storage_service.dart';
import '../services/chat_r2_storage_service.dart';
import '../services/image_compression_service.dart';
import '../services/media_compressor_service.dart';
import '../services/video_thumbnail_service.dart';
import '../services/app_notification_service.dart';
import '../services/chat_privacy_service.dart';
import '../services/chat_theme_service.dart';
import '../services/media_deduplication_service.dart';
import '../services/chat_encryption_service.dart';
import '../services/app_sound_service.dart';

class DirectChatProvider extends ChangeNotifier {
  DirectChatProvider() {
    ChatPrivacyService.instance.addListener(_onPrivacySettingChanged);
  }

  void _onPrivacySettingChanged() {
    notifyListeners();
  }
  final DirectChatService _chatService = DirectChatService.instance;
  final ImagePicker _picker = ImagePicker();

  UserModel? _currentUser;
  UserModel? get currentUser => _currentUser;

  String _userConnectCode = '';
  String get userConnectCode => _userConnectCode;

  final Set<String> _mutedChatIds = {};
  bool isChatMuted(String connectionId) => _mutedChatIds.contains(connectionId);

  List<DirectConnectionModel> _connections = [];
  List<DirectConnectionModel> get connections => _connections;

  /// Total unread messages across all active connected chats
  int getTotalUnreadCount(String myId) {
    if (myId.isEmpty) return 0;
    int sum = 0;
    final Set<String> countedPeers = {};
    for (final conn in _connections) {
      if (conn.isConnected && (conn.user1Id == myId || conn.user2Id == myId)) {
        final peerId = conn.getOtherUserId(myId);
        if (countedPeers.contains(peerId)) continue;
        countedPeers.add(peerId);
        // If this chat is currently open and active in foreground, count is 0
        if (_activeChatId != null) {
          final canon = DirectConnectionModel.getCanonicalId(conn.user1Id, conn.user2Id);
          if (_activeChatId == conn.connectionId ||
              _activeChatId == canon ||
              (peerId.isNotEmpty && _activeChatId!.contains(peerId))) {
            continue;
          }
        }
        sum += conn.getUnreadCount(myId);
      }
    }
    return sum;
  }

  /// Total incoming friend / connection requests
  int getPendingRequestsCount(String myId) {
    if (myId.isEmpty) return 0;
    return _connections.where((c) => c.isIncomingRequest(myId)).length;
  }

  List<DirectChatMessageModel> _activeMessages = [];
  List<DirectChatMessageModel> get activeMessages => _activeMessages;

  String? _activeChatId;
  String? get activeChatId => _activeChatId;

  bool? _isActiveChatIsUser1;
  bool? get isActiveChatIsUser1 => _isActiveChatIsUser1;

  DirectChatMessageModel? _replyingToMessage;
  DirectChatMessageModel? get replyingToMessage => _replyingToMessage;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  /// Monotonic timestamp counter to guarantee rapid back-to-back sends always have strictly increasing timestamps
  static int _lastMsgTimestampMs = 0;
  static DateTime _getMonotonicTimestamp() {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (nowMs <= _lastMsgTimestampMs) {
      _lastMsgTimestampMs++;
    } else {
      _lastMsgTimestampMs = nowMs;
    }
    return DateTime.fromMillisecondsSinceEpoch(_lastMsgTimestampMs);
  }

  /// Sequential queue to guarantee rapid fast sends are processed in strict order without dropping or skipping messages
  Future<void> _sendLock = Future.value();
  Future<T> _runSequentialSend<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _sendLock = _sendLock.then((_) async {
      try {
        final res = await action();
        completer.complete(res);
      } catch (e, st) {
        completer.completeError(e, st);
      }
    }, onError: (_) async {
      try {
        final res = await action();
        completer.complete(res);
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  bool _isUploadingMedia = false;
  bool get isUploadingMedia => _isUploadingMedia;

  double _uploadProgress = 0.0;
  double get uploadProgress => _uploadProgress;

  String _uploadStatusText = '';
  String get uploadStatusText => _uploadStatusText;

  void _setUploadState({required bool isUploading, double progress = 0.0, String statusText = ''}) {
    _isUploadingMedia = isUploading;
    _uploadProgress = progress;
    _uploadStatusText = statusText;
    notifyListeners();
  }

  StreamSubscription? _connectionsSubscription;
  StreamSubscription? _messagesSubscription;

  final Map<String, DateTime> _lastSeenMessageTimes = {};

  /// Initialize User Direct Chat Hub
  Future<void> init(UserModel user) async {
    try {
      final sp = await SharedPreferences.getInstance();
      final list = sp.getStringList('chat_muted_ids') ?? [];
      _mutedChatIds.clear();
      _mutedChatIds.addAll(list);
    } catch (_) {}

    if (_currentUser?.uid == user.uid && _userConnectCode.isNotEmpty) {
      _currentUser = user;
      if (_connectionsSubscription == null) {
        _listenToConnections();
      }
      notifyListeners();
      return;
    }
    _currentUser = user;
    _userConnectCode = await _chatService.getOrGenerateUserConnectCode(user);
    _listenToConnections();
    _chatService.broadcastPresence(user.uid, true);
    unawaited(_chatService.probeAllPeersPresence(user.uid));
    unawaited(_chatService.syncConnectionsWithCloud(user.uid));
    unawaited(_chatService.syncPendingMessagesFromCloud(user.uid));
    notifyListeners();
  }

  /// Dynamically update current user's profile info across DirectChatProvider
  void updateCurrentUser(UserModel user) {
    _currentUser = user;
    notifyListeners();
  }

  /// Reset provider state on logout
  void reset() {
    _connectionsSubscription?.cancel();
    _connectionsSubscription = null;
    _messagesSubscription?.cancel();
    _messagesSubscription = null;
    final oldUid = _currentUser?.uid;
    if (oldUid != null && oldUid.isNotEmpty) {
      unawaited(_chatService.broadcastPresence(oldUid, false));
    }
    _currentUser = null;
    _userConnectCode = '';
    _connections = [];
    _activeMessages = [];
    _activeChatId = null;
    _isActiveChatIsUser1 = null;
    _replyingToMessage = null;
    _chatService.resetSession();
    notifyListeners();
  }

  void _listenToConnections() {
    if (_currentUser == null || isGuestUser) return;
    _connectionsSubscription?.cancel();
    _connectionsSubscription =
        _chatService.streamUserConnections(_currentUser!.uid).listen((conns) {
      for (var conn in conns) {
        _lastSeenMessageTimes[conn.connectionId] = conn.lastMessageTime;
      }
      _connections = conns;
      notifyListeners();
    });
  }

  bool get isGuestUser =>
      _currentUser == null ||
      _currentUser!.uid.startsWith('guest_') ||
      _currentUser!.email == 'guest@linkstream.app';

  /// Connect with a Friend
  Future<DirectConnectionModel?> connectWithFriend(String codeOrUid) async {
    if (_currentUser == null || isGuestUser) return null;
    _isLoading = true;
    notifyListeners();

    try {
      final conn = await _chatService.connectWithUser(
        currentUser: _currentUser!,
        targetCodeOrUid: codeOrUid,
      );
      _isLoading = false;
      notifyListeners();

      AppNotificationService.showAppNotification(
        title: "👋 Request Sent",
        body:
            "Connection request sent to ${conn.getOtherUserName(_currentUser!.uid)}",
        payload:
            jsonEncode({'type': 'chat', 'connectionId': conn.connectionId}),
      );

      return conn;
    } catch (e) {
      debugPrint("Connect with friend error: $e");
      _isLoading = false;
      notifyListeners();
      return null;
    }
  }

  /// Accept incoming Connection Request
  Future<DirectConnectionModel?> acceptConnectionRequest(String connectionId) async {
    if (_currentUser == null) return null;
    _isLoading = true;
    notifyListeners();

    try {
      final updated = await _chatService.acceptConnectionRequest(
        currentUser: _currentUser!,
        connectionId: connectionId,
      );
      _isLoading = false;
      notifyListeners();
      return updated;
    } catch (e) {
      debugPrint("Error accepting request: $e");
      _isLoading = false;
      notifyListeners();
      return null;
    }
  }

  /// Decline / Cancel Connection Request
  Future<bool> declineConnectionRequest(String connectionId) async {
    if (_currentUser == null || isGuestUser) return false;
    _isLoading = true;
    notifyListeners();

    try {
      final success = await _chatService.declineConnectionRequest(
        currentUser: _currentUser!,
        connectionId: connectionId,
      );
      _isLoading = false;
      notifyListeners();
      return success;
    } catch (e) {
      debugPrint("Error declining request: $e");
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Delete / Remove a Connection completely
  Future<bool> deleteConnection(String connectionId) async {
    if (_currentUser == null || isGuestUser) return false;
    _isLoading = true;
    notifyListeners();

    try {
      final success = await _chatService.deleteConnection(
        currentUser: _currentUser!,
        connectionId: connectionId,
      );
      _isLoading = false;
      notifyListeners();
      return success;
    } catch (e) {
      debugPrint("Error deleting connection: $e");
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// 🔍 Lookup active connection by connectionId, canonical ID, or participant UID
  DirectConnectionModel? getConnection(String connectionId) {
    if (connectionId.isEmpty) return null;
    final canon = DirectConnectionModel.canonicalize(connectionId);
    for (final c in _connections) {
      if (c.connectionId == connectionId ||
          c.connectionId == canon ||
          DirectConnectionModel.canonicalize(c.connectionId) == canon ||
          DirectConnectionModel.getCanonicalId(c.user1Id, c.user2Id) == canon) {
        return c;
      }
    }
    return null;
  }

  /// 🚫 Check if a specific target user is blocked by me
  bool isUserBlocked(String targetUserId) {
    if (_currentUser == null || isGuestUser) return false;
    return _connections.any((c) =>
        c.getOtherUserId(_currentUser!.uid) == targetUserId &&
        c.isBlockedByMe(_currentUser!.uid));
  }

  /// 🚫 Check if a connection is blocked by me
  bool isConnectionBlocked(String connectionId) {
    if (_currentUser == null || isGuestUser) return false;
    final conn = _connections.firstWhere(
      (c) => c.connectionId == connectionId,
      orElse: () => DirectConnectionModel(
        connectionId: connectionId,
        user1Id: '',
        user1Name: '',
        user2Id: '',
        user2Name: '',
        lastMessageTime: DateTime.now(),
        createdAt: DateTime.now(),
      ),
    );
    return conn.isBlockedByMe(_currentUser!.uid);
  }

  /// 🚫 Check if I am blocked by peer
  bool isBlockedByPeer(String connectionId) {
    if (_currentUser == null || isGuestUser) return false;
    final conn = _connections.firstWhere(
      (c) => c.connectionId == connectionId,
      orElse: () => DirectConnectionModel(
        connectionId: connectionId,
        user1Id: '',
        user1Name: '',
        user2Id: '',
        user2Name: '',
        lastMessageTime: DateTime.now(),
        createdAt: DateTime.now(),
      ),
    );
    return conn.isBlockedByOther(_currentUser!.uid);
  }

  /// 📋 Get list of all users blocked by me
  List<BlockedUserModel> getBlockedUsers() {
    if (_currentUser == null) return [];
    final myUid = _currentUser!.uid;
    final list = <BlockedUserModel>[];
    for (final c in _connections) {
      if (c.isBlockedByMe(myUid)) {
        list.add(BlockedUserModel(
          userId: c.getOtherUserId(myUid),
          userName: c.getOtherUserName(myUid),
          userPhoto: c.getOtherUserPhoto(myUid),
          connectionId: c.connectionId,
          blockedAt: c.lastMessageTime,
        ));
      }
    }
    return list;
  }

  /// Open 1-to-1 Chat Screen & Load Messages
  Future<void> openChat(String connectionId, {bool? isUser1, UserModel? user}) async {
    if (user != null) {
      _currentUser = user;
      ChatThemeService.instance.setCurrentUserId(user.uid);
    }

    String canonicalConnId = connectionId;
    if (_currentUser != null) {
      final myUid = _currentUser!.uid;
      for (final c in _connections) {
        if (c.connectionId == connectionId ||
            DirectConnectionModel.getCanonicalId(c.user1Id, c.user2Id) == connectionId) {
          final other = c.getOtherUserId(myUid);
          if (other.isNotEmpty && other != myUid) {
            canonicalConnId = DirectConnectionModel.getCanonicalId(myUid, other);
            break;
          }
        }
      }
    }
    canonicalConnId = DirectConnectionModel.canonicalize(canonicalConnId);

    _activeChatId = canonicalConnId;
    _isActiveChatIsUser1 = isUser1;
    _replyingToMessage = null;
    _chatService.setActiveChat(canonicalConnId);

    // ⚡ 0ms INSTANT IN-MEMORY SEEDING (Prevents 1-second blank/empty chat screen!)
    final memoryMsgs = _chatService.getMemoryMessages(canonicalConnId) ??
        (connectionId != canonicalConnId ? _chatService.getMemoryMessages(connectionId) : null);
    if (memoryMsgs != null && memoryMsgs.isNotEmpty) {
      _activeMessages = List.from(memoryMsgs);
    } else if (_activeMessages.isNotEmpty && _activeMessages.first.chatId != canonicalConnId) {
      _activeMessages = [];
    }

    notifyListeners();

    AppNotificationService.dismissChatNotification(canonicalConnId);
    if (connectionId != canonicalConnId) {
      AppNotificationService.dismissChatNotification(connectionId);
    }

    // Set online status in chat with reliable isUser1 indicator
    if (_currentUser != null) {
      _chatService.setUserOnlineStatus(
        connectionId: canonicalConnId,
        currentUserId: _currentUser!.uid,
        isOnline: true,
        isUser1: _isActiveChatIsUser1,
      );

      // Probe peer presence directly from Go Server
      final peerId = DirectConnectionModel.extractPeerId(canonicalConnId, _currentUser!.uid);
      if (peerId.isNotEmpty) {
        _chatService.probePeerPresence(peerId);
      }
    }

    // 1. Always seed Local Cached Messages from disk and merge with active memory and journal
    final cached =
        await ChatLocalStorageService.loadLocalCachedMessages(canonicalConnId);
    final alternateCached = (connectionId != canonicalConnId)
        ? await ChatLocalStorageService.loadLocalCachedMessages(connectionId)
        : <DirectChatMessageModel>[];
    final journal = await DirectChatService.loadJournaledQuickReplies(canonicalConnId);

    if (cached.isNotEmpty || alternateCached.isNotEmpty || journal.isNotEmpty) {
      final msgMap = <String, DirectChatMessageModel>{};
      for (final m in cached) {
        msgMap[m.id] = m;
      }
      for (final m in alternateCached) {
        msgMap[m.id] = m;
      }
      for (final m in journal) {
        msgMap[m.id] = m;
      }
      for (final m in _activeMessages) {
        msgMap[m.id] = m;
      }
      final merged = msgMap.values.toList();
      merged.sort((a, b) => a.timestamp.compareTo(b.timestamp));
      _activeMessages = merged;
      notifyListeners();
    }

    // 1.5. Proactively sync pending messages from Cloudflare D1 so message box is always up to date
    if (_currentUser != null && _currentUser!.uid.isNotEmpty) {
      unawaited(_chatService.syncPendingMessagesFromCloud(_currentUser!.uid));
      unawaited(_chatService.syncMessagesForChat(canonicalConnId, _currentUser!.uid));
      if (connectionId != canonicalConnId) {
        unawaited(_chatService.syncMessagesForChat(connectionId, _currentUser!.uid));
      }
    }

    // 2. Stream Real-Time Messages from Local Storage with E2EE Decryption
    _messagesSubscription?.cancel();
    _messagesSubscription =
        _chatService.streamMessages(canonicalConnId).listen((messages) async {
      // Overwrite/reconcile status: incoming stream represents ground-truth latest state
      final msgMap = <String, DirectChatMessageModel>{};
      for (final m in _activeMessages) {
        msgMap[m.id] = m;
      }
      final myUid = _currentUser?.uid ?? '';
      bool anyUnreadIncoming = false;
      for (final m in messages) {
        final existing = msgMap[m.id];
        final isIncoming = (myUid.isNotEmpty && m.senderId != myUid) ||
            (m.receiverId == myUid && myUid.isNotEmpty);
        final shouldMarkRead = isIncoming &&
            (_activeChatId == canonicalConnId || _activeChatId == connectionId);

        if (shouldMarkRead && m.status != MessageDeliveryStatus.read) {
          anyUnreadIncoming = true;
        }

        if (existing != null) {
          // If actively viewing or stream has more advanced delivery status, preserve it
          final bestStatus = shouldMarkRead
              ? MessageDeliveryStatus.read
              : (m.status.index > existing.status.index ? m.status : existing.status);

          final isAlreadyConsumed = (existing.extraData?['isConsumed'] == true) || (m.extraData?['isConsumed'] == true);
          final mergedExtra = Map<String, dynamic>.from(m.extraData ?? {});
          if (isAlreadyConsumed) {
            mergedExtra['isConsumed'] = true;
            if (existing.extraData?['consumedAt'] != null) {
              mergedExtra['consumedAt'] = existing.extraData!['consumedAt'];
            }
          }

          if (existing.extraData?['firstOpenedAt'] != null && mergedExtra['firstOpenedAt'] == null) {
            mergedExtra['firstOpenedAt'] = existing.extraData!['firstOpenedAt'];
          }
          if (existing.extraData?['timerExpiresAt'] != null && mergedExtra['timerExpiresAt'] == null) {
            mergedExtra['timerExpiresAt'] = existing.extraData!['timerExpiresAt'];
          }
          final expStr = mergedExtra['timerExpiresAt'] as String?;
          if (expStr != null) {
            final exp = DateTime.tryParse(expStr);
            if (exp != null && DateTime.now().isAfter(exp)) {
              mergedExtra['isConsumed'] = true;
            }
          }
          final bool isConsumedFinal = isAlreadyConsumed || (mergedExtra['isConsumed'] == true);

          msgMap[m.id] = m.copyWith(
            status: bestStatus,
            deliveredAt: m.deliveredAt ?? existing.deliveredAt,
            readAt: shouldMarkRead
                ? (m.readAt ?? DateTime.now())
                : (m.readAt ?? existing.readAt),
            localFilePath: isConsumedFinal
                ? null
                : ((m.localFilePath != null && m.localFilePath!.isNotEmpty)
                    ? m.localFilePath
                    : existing.localFilePath),
            mediaUrl: isConsumedFinal ? null : (m.mediaUrl ?? existing.mediaUrl),
            extraData: mergedExtra,
          );
        } else {
          msgMap[m.id] = shouldMarkRead
              ? m.copyWith(
                  status: MessageDeliveryStatus.read,
                  readAt: m.readAt ?? DateTime.now(),
                )
              : m;
        }
      }
      final merged = msgMap.values.toList()
        ..sort((a, b) {
          final cmp = a.timestamp.compareTo(b.timestamp);
          if (cmp != 0) return cmp;
          return a.id.compareTo(b.id);
        });
      _activeMessages = merged;
      notifyListeners();

      if (anyUnreadIncoming && myUid.isNotEmpty) {
        unawaited(_chatService.markAsRead(canonicalConnId, myUid, isUser1: isUser1));
        if (connectionId != canonicalConnId) {
          unawaited(_chatService.markAsRead(connectionId, myUid, isUser1: isUser1));
        }
      }

      ChatLocalStorageService.cacheMessagesLocally(
        chatId: canonicalConnId,
        messages: merged,
      );

      _autoCacheMedia(messages, canonicalConnId);
    });
  }

  /// Sets whether the user is actively viewing the latest messages in the current chat
  void setViewingLatestMessages(bool isViewing, String connectionId) {
    _chatService.setViewingLatestMessages(isViewing, chatId: connectionId);
  }

  /// Reloads active chat messages from disk and memory to keep chat view updated
  Future<void> refreshActiveMessages(String connectionId) async {
    final canon = DirectConnectionModel.canonicalize(connectionId);
    final msgs = await _chatService.refreshChatMessages(canon);
    if (msgs.isNotEmpty) {
      final msgMap = <String, DirectChatMessageModel>{};
      for (final m in _activeMessages) {
        msgMap[m.id] = m;
      }
      for (final m in msgs) {
        final existing = msgMap[m.id];
        if (existing != null) {
          final bestStatus = m.status.index > existing.status.index ? m.status : existing.status;
          msgMap[m.id] = m.copyWith(
            status: bestStatus,
            deliveredAt: m.deliveredAt ?? existing.deliveredAt,
            readAt: m.readAt ?? existing.readAt,
            localFilePath: (m.localFilePath != null && m.localFilePath!.isNotEmpty)
                ? m.localFilePath
                : existing.localFilePath,
          );
        } else {
          msgMap[m.id] = m;
        }
      }
      final merged = msgMap.values.toList()
        ..sort((a, b) {
          final cmp = a.timestamp.compareTo(b.timestamp);
          if (cmp != 0) return cmp;
          return a.id.compareTo(b.id);
        });
      _activeMessages = merged;
      notifyListeners();
    }
  }

  /// Auto-cache media to phone local storage and permanently link to message model
  Future<void> _autoCacheMedia(
      List<DirectChatMessageModel> messages, String connectionId) async {
    bool hasUpdates = false;
    for (var msg in messages) {
      // 🔒 NEVER cache view_once messages to disk — they must stay in-memory only
      if (msg.isViewOnce) continue;

      if ((msg.type == DirectMessageType.image ||
              msg.type == DirectMessageType.video ||
              msg.type == DirectMessageType.audio) &&
          msg.mediaUrl != null &&
          msg.mediaUrl!.isNotEmpty) {
        
        // Skip if localFilePath is already valid on disk
        if (msg.localFilePath != null &&
            msg.localFilePath!.isNotEmpty &&
            File(msg.localFilePath!).existsSync()) {
          continue;
        }

        final localPath = await ChatLocalStorageService.downloadAndCacheMedia(
          mediaUrl: msg.mediaUrl!,
          type: msg.type,
          connectionId: connectionId,
        );

        if (localPath != null && localPath.isNotEmpty) {
          msg.localFilePath = localPath;
          hasUpdates = true;
        }
      }
    }

    if (hasUpdates) {
      // Re-cache messages with updated localFilePath so they persist permanently on disk
      await ChatLocalStorageService.cacheMessagesLocally(
        chatId: connectionId,
        messages: _activeMessages,
      );
      notifyListeners();
    }
  }

  /// Manually trigger mark conversation as read
  Future<void> markConversationAsRead(String connectionId) async {
    if (_currentUser != null) {
      final myUid = _currentUser!.uid;
      final canonConn = DirectConnectionModel.canonicalize(connectionId);
      final extractedPeer = DirectConnectionModel.extractPeerId(connectionId, myUid);
      bool localChanged = false;

      for (int i = 0; i < _connections.length; i++) {
        final c = _connections[i];
        final cCanon = (c.user1Id.isNotEmpty && c.user2Id.isNotEmpty)
            ? DirectConnectionModel.getCanonicalId(c.user1Id, c.user2Id)
            : DirectConnectionModel.canonicalize(c.connectionId);
        final cOther = c.getOtherUserId(myUid);
        if (c.connectionId == connectionId ||
            c.connectionId == canonConn ||
            cCanon == connectionId ||
            cCanon == canonConn ||
            c.user1Id == connectionId ||
            c.user2Id == connectionId ||
            (cOther.isNotEmpty &&
                (cOther == connectionId ||
                    cOther == extractedPeer ||
                    connectionId.contains(cOther)))) {
          if (c.getUnreadCount(myUid) > 0 || c.unreadCountUser1 > 0 || c.unreadCountUser2 > 0) {
            _connections[i] = c.copyWithResetUnread(myUid);
            localChanged = true;
          }
        }
      }

      // Also mark active messages in memory as read so disk cache stays 100% read
      bool activeMsgChanged = false;
      for (int i = 0; i < _activeMessages.length; i++) {
        final m = _activeMessages[i];
        final isIncoming = (myUid.isNotEmpty && m.senderId != myUid) ||
            (m.receiverId == myUid && myUid.isNotEmpty);
        if (isIncoming && m.status != MessageDeliveryStatus.read && !m.isDeleted) {
          _activeMessages[i] = m.copyWith(
            status: MessageDeliveryStatus.read,
            readAt: DateTime.now(),
          );
          activeMsgChanged = true;
        }
      }

      if (activeMsgChanged) {
        unawaited(ChatLocalStorageService.cacheMessagesLocally(
          chatId: connectionId,
          messages: _activeMessages,
        ));
        if (canonConn != connectionId) {
          unawaited(ChatLocalStorageService.cacheMessagesLocally(
            chatId: canonConn,
            messages: _activeMessages,
          ));
        }
      }

      if (localChanged || activeMsgChanged) {
        notifyListeners();
      }

      final isUser1Val = _isActiveChatIsUser1;
      final changed = await _chatService.markAsRead(
        connectionId,
        _currentUser!.uid,
        isUser1: isUser1Val,
      );
      if (canonConn != connectionId) {
        unawaited(_chatService.markAsRead(
          canonConn,
          _currentUser!.uid,
          isUser1: isUser1Val,
        ));
      }
      if (changed || localChanged || activeMsgChanged) {
        notifyListeners();
      }
    }
  }

  /// Close Active Chat
  void closeChat() {
    if (_activeChatId != null && _currentUser != null) {
      _chatService.setTypingStatus(
        connectionId: _activeChatId!,
        currentUserId: _currentUser!.uid,
        isTyping: false,
        isUser1: _isActiveChatIsUser1,
      );
    }

    _chatService.setViewingLatestMessages(false);
    _chatService.setActiveChat(null);
    _messagesSubscription?.cancel();
    _messagesSubscription = null;
    _activeChatId = null;
    _isActiveChatIsUser1 = null;
    // Keep _activeMessages intact during pop transition so the screen never flashes empty
    _replyingToMessage = null;
  }

  /// Set Message to Reply To
  void setReplyingTo(DirectChatMessageModel? message) {
    _replyingToMessage = message;
    notifyListeners();
  }

  /// Clear Quoted Reply
  void clearReplyingTo() {
    _replyingToMessage = null;
    notifyListeners();
  }

  /// Set Typing Indicator Status
  void setTyping(String connectionId, bool isTyping, {bool? isUser1}) {
    if (_currentUser == null || isGuestUser) return;

    _chatService.setTypingStatus(
      connectionId: connectionId,
      currentUserId: _currentUser!.uid,
      isTyping: isTyping,
      isUser1: isUser1 ?? _isActiveChatIsUser1,
    );
  }

  /// Set User Online / Offline Status
  void setUserOnline(String connectionId, bool isOnline, {bool? isUser1}) {
    if (_currentUser == null || isGuestUser) return;
    _chatService.setUserOnlineStatus(
      connectionId: connectionId,
      currentUserId: _currentUser!.uid,
      isOnline: isOnline,
      isUser1: isUser1 ?? _isActiveChatIsUser1,
    );
  }

  /// Send Text Message (0ms Instant Optimistic UI + Background E2EE WebSocket Transmission)
  Future<void> sendTextMessage({
    required String connectionId,
    required String receiverId,
    required String text,
  }) async {
    final trimmedText = text.trim();
    if (_currentUser == null || isGuestUser || trimmedText.isEmpty) return;

    // Instantly reset typing state when message is sent
    setTyping(connectionId, false);

    final reply = _replyingToMessage;
    _replyingToMessage = null;

    final effectiveChatId = (_currentUser!.uid.isNotEmpty && receiverId.isNotEmpty && _currentUser!.uid != receiverId)
        ? DirectConnectionModel.getCanonicalId(_currentUser!.uid, receiverId)
        : DirectConnectionModel.canonicalize(connectionId);

    final msgId = DirectChatService.generateMessageId(_currentUser!.uid);

    // ⚡ 1. 0ms INSTANT SYNCHRONOUS OPTIMISTIC MESSAGE CREATION
    final localDisplayMsg = DirectChatMessageModel(
      id: msgId,
      chatId: effectiveChatId,
      senderId: _currentUser!.uid,
      senderName: _currentUser!.displayName,
      senderPhoto: _currentUser!.photoUrl,
      receiverId: receiverId,
      text: trimmedText,
      type: DirectMessageType.text,
      status: MessageDeliveryStatus.sending,
      timestamp: _getMonotonicTimestamp(),
      replyToMessageId: reply?.id,
      replyToText: reply != null
          ? (reply.type == DirectMessageType.text
              ? reply.text
              : reply.isSticker
                  ? "Sticker"
                  : reply.type == DirectMessageType.image
                      ? "📷 Photo"
                      : reply.type == DirectMessageType.video
                          ? "🎥 Video"
                          : "🎙️ Voice Message")
          : null,
      replyToSenderName: reply?.senderName,
      reactions: const {},
      isDeleted: false,
    );

    // ⚡ 0ms INSTANT VISUAL INJECTION ON SCREEN
    if (!_activeMessages.any((m) => m.id == localDisplayMsg.id)) {
      _activeMessages = [..._activeMessages, localDisplayMsg];
      notifyListeners();
    }

    _chatService.injectOptimisticMessageSync(effectiveChatId, localDisplayMsg);

    unawaited(AppSoundService.playMessageSentSound());

    // 🚀 2. Enqueue in strict sequential background queue to prevent dropping or skipping
    return _runSequentialSend(() async {
      await _chatService.sendPrecreatedMessage(
        message: localDisplayMsg,
        connectionId: connectionId,
      );

      final idx = _activeMessages.indexWhere((m) => m.id == msgId);
      if (idx >= 0 && _activeMessages[idx].status == MessageDeliveryStatus.sending) {
        _activeMessages = List.of(_activeMessages);
        _activeMessages[idx] = _activeMessages[idx].copyWith(status: MessageDeliveryStatus.sent);
        notifyListeners();
      }
    });
  }

  /// 📍 Send Location Message (0ms Instant Optimistic UI + Background E2EE)
  Future<void> sendLocationMessage({
    required String connectionId,
    required String receiverId,
    required double latitude,
    required double longitude,
    String? address,
    String? locationName,
  }) async {
    if (_currentUser == null || isGuestUser) return;

    setTyping(connectionId, false);

    final reply = _replyingToMessage;
    _replyingToMessage = null;
    notifyListeners();

    final cleanName = locationName?.trim().isNotEmpty == true
        ? locationName!.trim()
        : 'Current Location';
    final cleanAddress = address?.trim().isNotEmpty == true
        ? address!.trim()
        : '${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)}';
    final displayText = '📍 $cleanName - $cleanAddress';

    final extraData = {
      'latitude': latitude,
      'longitude': longitude,
      'address': cleanAddress,
      'locationName': cleanName,
      'mapsUrl': 'https://www.google.com/maps/search/?api=1&query=$latitude,$longitude',
    };

    final msg = await _chatService.sendMessage(
      connectionId: connectionId,
      sender: _currentUser!,
      receiverId: receiverId,
      text: displayText,
      type: DirectMessageType.location,
      replyToMessageId: reply?.id,
      replyToText: reply != null
          ? (reply.type == DirectMessageType.text
              ? reply.text
              : reply.type == DirectMessageType.location
                  ? '📍 Location'
                  : reply.isSticker
                      ? 'Sticker'
                      : reply.type == DirectMessageType.image
                          ? '📷 Photo'
                          : reply.type == DirectMessageType.video
                              ? '🎥 Video'
                              : '🎙️ Voice Message')
          : null,
      replyToSenderName: reply?.senderName,
      extraData: extraData,
    );

    if (!_activeMessages.any((m) => m.id == msg.id)) {
      _activeMessages = [..._activeMessages, msg];
      notifyListeners();
    }
  }

  /// ↗️ Forward Message (WhatsApp-style)
  /// Forwards any message (text or media) to a target chat.
  /// Media is NEVER re-uploaded: reuses mediaUrl, fileHash, dimensions, etc. directly.
  /// 0ms instant delivery, 0 bytes re-uploaded.
  Future<bool> forwardMessage({
    required DirectChatMessageModel originalMessage,
    required String targetConnectionId,
    required String targetReceiverId,
  }) async {
    if (_currentUser == null || isGuestUser) return false;

    // Ephemeral / View Once messages cannot be forwarded
    if (originalMessage.isViewOnce) {
      debugPrint("🔒 View Once messages cannot be forwarded.");
      return false;
    }

    try {
      final extra = Map<String, dynamic>.from(originalMessage.extraData ?? {});
      extra['isForwarded'] = true;
      if (originalMessage.fileHash != null) {
        extra['fileHash'] = originalMessage.fileHash;
      }

      final forwardedMsg = await _chatService.sendMessage(
        connectionId: targetConnectionId,
        sender: _currentUser!,
        receiverId: targetReceiverId,
        text: originalMessage.text,
        type: originalMessage.type,
        mediaUrl: originalMessage.mediaUrl,
        localFilePath: originalMessage.localFilePath,
        mediaDurationSeconds: originalMessage.mediaDurationSeconds,
        fileSizeBytes: originalMessage.fileSizeBytes,
        fileHash: originalMessage.fileHash,
        extraData: extra,
      );

      // If forwarding into active chat, immediately reflect in activeMessages
      if (_activeChatId == targetConnectionId &&
          !_activeMessages.any((m) => m.id == forwardedMsg.id)) {
        _activeMessages = [..._activeMessages, forwardedMsg];
        notifyListeners();
      }

      return forwardedMsg.id.isNotEmpty;
    } catch (e) {
      debugPrint("Forward message error: $e");
      return false;
    }
  }

  /// Send Watch Party Invite into Chat
  Future<void> sendWatchPartyInvite({
    required String connectionId,
    required String receiverId,
    required String roomCode,
    required String videoTitle,
    required String videoUrl,
  }) async {
    if (_currentUser == null || isGuestUser) return;
    await _chatService.sendWatchPartyInvite(
      connectionId: connectionId,
      sender: _currentUser!,
      receiverId: receiverId,
      roomCode: roomCode,
      videoTitle: videoTitle,
      videoUrl: videoUrl,
    );
  }

  /// Send Rich Media / In-App Content Share into Chat (Instagram/Telegram style)
  Future<void> sendRichMediaShare({
    required String connectionId,
    required String receiverId,
    required String shareType,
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
    if (_currentUser == null || isGuestUser) return;
    await _chatService.sendRichMediaShare(
      connectionId: connectionId,
      sender: _currentUser!,
      receiverId: receiverId,
      shareType: shareType,
      title: title,
      url: url,
      thumbnailUrl: thumbnailUrl,
      caption: caption,
      duration: duration,
      quality: quality,
      albumId: albumId,
      channelName: channelName,
      channelLogo: channelLogo,
      streamUrl: streamUrl,
      category: category,
      price: price,
      itemCount: itemCount,
      extra: extra,
    );
  }

  /// Send Link Share into Chat (Backwards compatible)
  Future<void> sendLinkShare({
    required String connectionId,
    required String receiverId,
    required String linkTitle,
    required String linkUrl,
    String? thumbnailUrl,
  }) async {
    if (_currentUser == null || isGuestUser) return;
    await _chatService.sendLinkShare(
      connectionId: connectionId,
      sender: _currentUser!,
      receiverId: receiverId,
      linkTitle: linkTitle,
      linkUrl: linkUrl,
      thumbnailUrl: thumbnailUrl,
    );
  }

  /// Set Disappearing Messages Timer (0 = Off, 24 = 24h, 168 = 7d)
  Future<void> setDisappearingTimer({
    required String connectionId,
    required int timerHours,
  }) async {
    await _chatService.setDisappearingTimer(
      connectionId: connectionId,
      timerHours: timerHours,
    );
  }

  /// Toggle Emoji Reaction
  Future<void> reactToMessage({
    required String connectionId,
    required String messageId,
    required String emoji,
  }) async {
    if (_currentUser == null || isGuestUser) return;
    await _chatService.toggleReaction(
      connectionId: connectionId,
      messageId: messageId,
      userId: _currentUser!.uid,
      emoji: emoji,
    );
  }

  /// ⏱️ Record first opened timestamp and timer expiry for timed ephemeral messages
  Future<void> recordEphemeralFirstOpened({
    required String connectionId,
    required String messageId,
    required DateTime expiresAt,
  }) async {
    final idx = _activeMessages.indexWhere((m) => m.id == messageId);
    if (idx >= 0) {
      final existing = _activeMessages[idx];
      final updatedExtra = Map<String, dynamic>.from(existing.extraData ?? {});
      if (updatedExtra['firstOpenedAt'] == null) {
        updatedExtra['firstOpenedAt'] = DateTime.now().toIso8601String();
        updatedExtra['timerExpiresAt'] = expiresAt.toIso8601String();
        _activeMessages[idx] = existing.copyWith(
          extraData: updatedExtra,
        );
        notifyListeners();
      }
    }

    await _chatService.recordEphemeralFirstOpened(
      connectionId: connectionId,
      messageId: messageId,
      expiresAt: expiresAt,
    );
  }

  /// 👁️ Ephemeral / View Once Consumed (0ms instant in-memory update + background sync)
  Future<void> consumeEphemeralMessage({
    required String connectionId,
    required String messageId,
  }) async {
    // ⚡ 1. 0ms INSTANT OPTIMISTIC IN-MEMORY CONSUMPTION
    final idx = _activeMessages.indexWhere((m) => m.id == messageId);
    if (idx >= 0) {
      final existing = _activeMessages[idx];
      final updatedExtra = Map<String, dynamic>.from(existing.extraData ?? {});
      if (updatedExtra['isConsumed'] != true) {
        updatedExtra['isConsumed'] = true;
        updatedExtra['consumedAt'] = DateTime.now().toIso8601String();
        _activeMessages[idx] = existing.copyWith(
          mediaUrl: null,
          localFilePath: null,
          extraData: updatedExtra,
        );
        notifyListeners();
      }
    }

    // ⚡ 2. Background service & persistence update
    await _chatService.consumeEphemeralMessage(
      connectionId: connectionId,
      messageId: messageId,
    );
  }

  /// Delete Message
  /// 🗑️ Delete message for everyone (WhatsApp style)
  Future<void> deleteMessageForEveryone({
    required String connectionId,
    required String messageId,
  }) async {
    await _chatService.deleteMessageForEveryone(
      connectionId: connectionId,
      messageId: messageId,
    );
    final idx = _activeMessages.indexWhere((m) => m.id == messageId);
    if (idx >= 0) {
      _activeMessages[idx] = _activeMessages[idx].copyWith(
        isDeleted: true,
        text: "🚫 This message was deleted",
        mediaUrl: null,
      );
      notifyListeners();
    }
  }

  /// 🗑️ Delete message for me (WhatsApp style)
  Future<void> deleteMessageForMe({
    required String connectionId,
    required String messageId,
  }) async {
    await _chatService.deleteMessageForMe(
      connectionId: connectionId,
      messageId: messageId,
    );
    _activeMessages.removeWhere((m) => m.id == messageId);
    notifyListeners();
  }

  /// Compatibility alias for deleteMessage
  Future<void> deleteMessage({
    required String connectionId,
    required String messageId,
  }) =>
      deleteMessageForEveryone(
        connectionId: connectionId,
        messageId: messageId,
      );

  /// Clear all messages in active chat
  Future<void> clearChatHistory(String connectionId) async {
    _activeMessages = [];
    notifyListeners();
    await _chatService.clearChatHistory(connectionId);
  }

  /// Delete chat connection and all messages
  Future<void> deleteChatConnection(String connectionId) async {
    closeChat();
    await _chatService.deleteChatConnection(connectionId);
  }

  /// Mute chat notifications
  Future<void> muteChat(String connectionId, {Duration? duration}) async {
    _mutedChatIds.add(connectionId);
    notifyListeners();
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setStringList('chat_muted_ids', _mutedChatIds.toList());
      if (duration != null) {
        Timer(duration, () {
          unmuteChat(connectionId);
        });
      }
    } catch (_) {}
  }

  /// Unmute chat notifications
  Future<void> unmuteChat(String connectionId) async {
    _mutedChatIds.remove(connectionId);
    notifyListeners();
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setStringList('chat_muted_ids', _mutedChatIds.toList());
    } catch (_) {}
  }

  bool _isVideoPath(String path) {
    final lower = path.toLowerCase();
    return lower.endsWith('.mp4') ||
        lower.endsWith('.mov') ||
        lower.endsWith('.mkv') ||
        lower.endsWith('.avi') ||
        lower.endsWith('.webm') ||
        lower.endsWith('.3gp');
  }

  /// Send Image with WebP Compression (Instant Optimistic UI + Background Compress & Upload)
  Future<bool> sendImage({
    required String connectionId,
    required String receiverId,
    ImageSource source = ImageSource.gallery,
    String? caption,
    String? customFilePath,
    int? ephemeralViewSeconds,
  }) async {
    if (_currentUser == null || isGuestUser) return false;

    try {
      String? targetPath = customFilePath;

      if (targetPath == null) {
        final picked = await _picker.pickImage(
          source: source,
          imageQuality: 80,
          maxWidth: 1920,
          maxHeight: 1920,
        );
        if (picked == null) return false;
        targetPath = picked.path;
      }

      // Auto-route video files picked to sendVideo
      if (_isVideoPath(targetPath)) {
        await sendVideo(
          connectionId: connectionId,
          receiverId: receiverId,
          customFilePath: targetPath,
          caption: caption,
          ephemeralViewSeconds: ephemeralViewSeconds,
        );
        return true;
      }

      final file = File(targetPath);
      if (!file.existsSync()) return false;

      final reply = _replyingToMessage;
      _replyingToMessage = null;

      final messageText = (caption != null && caption.trim().isNotEmpty)
          ? caption.trim()
          : "📷 Photo";

      int? imgWidth;
      int? imgHeight;
      try {
        final decoded = img.decodeImage(await file.readAsBytes());
        if (decoded != null) {
          imgWidth = decoded.width;
          imgHeight = decoded.height;
        }
      } catch (_) {}

      // ⚡ 1. 0ms INSTANT OPTIMISTIC RENDERING ON CHAT SCREEN
      final optimisticMsg = await _chatService.addOptimisticMediaMessage(
        connectionId: connectionId,
        sender: _currentUser!,
        receiverId: receiverId,
        type: DirectMessageType.image,
        localFilePath: targetPath,
        text: messageText,
        replyToMessageId: reply?.id,
        replyToText: reply?.text,
        replyToSenderName: reply?.senderName,
        extraData: {
          if (caption != null && caption.trim().isNotEmpty) 'caption': caption.trim(),
          if (imgWidth != null && imgHeight != null && imgWidth > 0 && imgHeight > 0) ...{
            'width': imgWidth,
            'height': imgHeight,
            'aspectRatio': imgWidth / imgHeight,
          },
          'format': 'webp',
          if (ephemeralViewSeconds != null && ephemeralViewSeconds > 0) ...{
            'isViewOnce': true,
            'viewDurationSeconds': ephemeralViewSeconds == 1 ? null : ephemeralViewSeconds,
            'viewMode': ephemeralViewSeconds == 1
                ? 'view_once'
                : '${ephemeralViewSeconds}s',
            'isConsumed': false,
          },
        },
      );

      // ⚡ 0ms INSTANT OPTIMISTIC DISPLAY IN ACTIVE MESSAGES
      if (!_activeMessages.any((m) => m.id == optimisticMsg.id)) {
        _activeMessages = [..._activeMessages, optimisticMsg];
        notifyListeners();
      }

      _setUploadState(
        isUploading: true,
        progress: 0.15,
        statusText: 'Compressing image...',
      );

      // 🚀 2. Background Compression & Cloudflare R2 Upload (Non-blocking)
      unawaited(() async {
        try {
          final rawBytes = await file.readAsBytes();

          // 🔒 View once: do NOT save to local disk or gallery — in-memory only on sender side
          final isViewOnce = ephemeralViewSeconds != null && ephemeralViewSeconds > 0;

          // ⚡ SMART DEDUPLICATION: Check if identical image has already been uploaded
          final fileHash = MediaDeduplicationService.instance.calculateHash(rawBytes);
          String? mediaUrl;
          if (!isViewOnce) {
            mediaUrl = await MediaDeduplicationService.instance.getExistingMediaUrl(fileHash);
          }

          // Convert & Compress to WebP + generate 5KB Micro-Thumbnail
          final compressed = await ImageCompressionService.processImageForChat(
            rawBytes: rawBytes,
            targetQuality: 80,
          );

          var bytes = compressed.webpBytes;

          // 🔒 SMART E2EE: If view_once image, encrypt raw bytes with AES-256 before uploading to Cloudflare R2!
          if (isViewOnce) {
            bytes = ChatEncryptionService.encryptBytes(bytes, connectionId);
          }

          final localPath = isViewOnce
              ? null
              : await ChatLocalStorageService.saveMediaLocally(
                  bytes: bytes,
                  extension: '.jpg',
                  type: DirectMessageType.image,
                  autoSaveToGallery: false, // gallery save happens inside saveMediaLocally based on setting
                );

          if (mediaUrl == null || mediaUrl.isEmpty) {
            _setUploadState(
              isUploading: true,
              progress: 0.50,
              statusText: isViewOnce ? 'Encrypting & uploading photo...' : 'Uploading image...',
            );

            final r2Result = await ChatR2StorageService.uploadChatMedia(
              bytes: bytes,
              fileName: isViewOnce
                  ? "e2ee_vo_${DateTime.now().millisecondsSinceEpoch}.bin"
                  : "img_${DateTime.now().millisecondsSinceEpoch}.jpg",
              expiryDays: isViewOnce ? 7 : 30, // View once files expire in 7 days
            );

            // 🛡️ Ensure media was uploaded successfully before sending
            if (!r2Result.success || r2Result.url == null || r2Result.url!.isEmpty) {
              debugPrint("❌ Background image upload failed: ${r2Result.error}");
              _setUploadState(isUploading: false);
              await _chatService.markMessageFailed(connectionId, optimisticMsg.id);
              return;
            }

            mediaUrl = r2Result.url;
            if (!isViewOnce && mediaUrl != null && mediaUrl.isNotEmpty) {
              await MediaDeduplicationService.instance.saveMediaHash(fileHash, mediaUrl);
            }
          } else {
            debugPrint("⚡ [Deduplication] Reusing existing image URL for hash $fileHash (0ms upload!)");
          }

          _setUploadState(
            isUploading: true,
            progress: 0.90,
            statusText: 'Finalizing...',
          );

          final finalWidth = compressed.width > 0 ? compressed.width : (imgWidth ?? 800);
          final finalHeight = compressed.height > 0 ? compressed.height : (imgHeight ?? 600);
          final finalRatio = (finalWidth > 0 && finalHeight > 0) ? (finalWidth / finalHeight) : 1.25;

          // 🚀 3. ONLY SEND TO PEER AFTER CONFIRMED UPLOAD / REUSED DEDUP URL
          await _chatService.finalizeMediaMessage(
            connectionId: connectionId,
            messageId: optimisticMsg.id,
            mediaUrl: mediaUrl,
            localFilePath: localPath ?? '', // view_once: null → ''; normal image: actual path
            fileSizeBytes: bytes.length,
            fileHash: fileHash,
            expiresAt: null,
            extraData: {
              if (compressed.microThumbnailBase64.isNotEmpty && !isViewOnce)
                'thumb': compressed.microThumbnailBase64,
              'width': finalWidth,
              'height': finalHeight,
              'aspectRatio': finalRatio,
              'originalSize': compressed.originalSizeBytes,
              'compressedSize': compressed.compressedSizeBytes,
              'fileHash': fileHash,
              if (isViewOnce) 'isEncrypted': true,
            },
          );

          _setUploadState(isUploading: false, progress: 1.0, statusText: '');
        } catch (e) {
          debugPrint("Background image processing/upload error: $e");
          _setUploadState(isUploading: false);
          await _chatService.markMessageFailed(connectionId, optimisticMsg.id);
        }
      }());

      return true;
    } catch (e) {
      debugPrint("Send image error: $e");
      _setUploadState(isUploading: false);
      return false;
    }
  }

  /// 🎨 Send GBoard / Keyboard Rich Content (Stickers, Animated WebP, GIFs, Images)
  /// WhatsApp-Style 0ms Instant Optimistic Placement + Background R2 Upload & Relay
  Future<bool> sendStickerOrRichContent({
    required String connectionId,
    required String receiverId,
    required Uint8List bytes,
    required String mimeType,
    String? caption,
  }) async {
    if (_currentUser == null || isGuestUser || bytes.isEmpty) return false;

    try {
      final isGif = mimeType.toLowerCase().contains('gif');
      final isWebp = mimeType.toLowerCase().contains('webp');
      final ext = isGif ? '.gif' : (isWebp ? '.webp' : '.png');
      final format = isGif ? 'gif' : 'sticker';

      // 1. Save locally to app cache/storage
      final localPath = await ChatLocalStorageService.saveMediaLocally(
        bytes: bytes,
        extension: ext,
        type: DirectMessageType.image,
      );

      final reply = _replyingToMessage;
      _replyingToMessage = null;
      notifyListeners();

      final messageText = caption?.trim().isNotEmpty == true
          ? caption!.trim()
          : (isGif ? 'GIF' : 'Sticker');

      // ⚡ 1. 0ms INSTANT OPTIMISTIC RENDERING ON CHAT SCREEN
      final optimisticMsg = await _chatService.addOptimisticMediaMessage(
        connectionId: connectionId,
        sender: _currentUser!,
        receiverId: receiverId,
        type: DirectMessageType.image,
        localFilePath: localPath,
        text: messageText,
        replyToMessageId: reply?.id,
        replyToText: reply?.text,
        replyToSenderName: reply?.senderName,
        extraData: {
          'isSticker': true,
          'format': format,
          'mimeType': mimeType,
          'width': 512,
          'height': 512,
          if (caption != null && caption.trim().isNotEmpty) 'caption': caption.trim(),
        },
      );

      // ⚡ 0ms INSTANT OPTIMISTIC DISPLAY IN ACTIVE MESSAGES
      if (!_activeMessages.any((m) => m.id == optimisticMsg.id)) {
        _activeMessages = [..._activeMessages, optimisticMsg];
        notifyListeners();
      }

      // 🚀 2. Background Cloudflare R2 Upload (Non-blocking)
      unawaited(() async {
        try {
          final fileName = "sticker_${DateTime.now().millisecondsSinceEpoch}$ext";
          final r2Result = await ChatR2StorageService.uploadChatMedia(
            bytes: bytes,
            fileName: fileName,
            expiryDays: 30,
          );

          if (!r2Result.success || r2Result.url == null || r2Result.url!.isEmpty) {
            debugPrint("❌ Background sticker upload failed: ${r2Result.error}");
            await _chatService.markMessageFailed(connectionId, optimisticMsg.id);
            return;
          }

          await _chatService.finalizeMediaMessage(
            connectionId: connectionId,
            messageId: optimisticMsg.id,
            mediaUrl: r2Result.url,
            localFilePath: localPath, // sticker path — always non-null here
            fileSizeBytes: bytes.length,
            expiresAt: null,
            extraData: {
              'isSticker': true,
              'format': format,
              'mimeType': mimeType,
              'width': 512,
              'height': 512,
            },
          );
        } catch (e) {
          debugPrint("Background sticker processing/upload error: $e");
          await _chatService.markMessageFailed(connectionId, optimisticMsg.id);
        }
      }());

      return true;
    } catch (e) {
      debugPrint("Send sticker error: $e");
      return false;
    }
  }

  /// 🎨 Send Sticker from Admin Catalog (URL or pre-uploaded asset)
  Future<bool> sendStickerMedia({
    required String connectionId,
    required String receiverId,
    required String stickerUrl,
    String? stickerName,
    bool isAnimated = false,
  }) async {
    if (_currentUser == null || isGuestUser || stickerUrl.isEmpty) return false;

    final reply = _replyingToMessage;
    _replyingToMessage = null;

    final isGif = stickerUrl.toLowerCase().contains('.gif');
    final isWebp = stickerUrl.toLowerCase().contains('.webp');
    final format = isGif ? 'gif' : 'sticker';

    final canonicalId = (receiverId.isNotEmpty && _currentUser?.uid.isNotEmpty == true && _currentUser!.uid != receiverId)
        ? DirectConnectionModel.getCanonicalId(_currentUser!.uid, receiverId)
        : DirectConnectionModel.canonicalize(connectionId);

    // Systematically record into Recent Stickers history
    unawaited(StickerService.instance.addRecentSticker(
      StickerMediaModel(
        id: stickerUrl.hashCode.toString(),
        url: stickerUrl,
        name: stickerName ?? 'Sticker',
        isAnimated: isAnimated,
      ),
    ));

    final msgId = DirectChatService.generateMessageId(_currentUser!.uid);

    // ⚡ 1. 0ms INSTANT SYNCHRONOUS OPTIMISTIC STICKER CREATION
    final optimisticMsg = DirectChatMessageModel(
      id: msgId,
      chatId: canonicalId,
      senderId: _currentUser!.uid,
      senderName: _currentUser!.displayName,
      senderPhoto: _currentUser!.photoUrl,
      receiverId: receiverId,
      type: DirectMessageType.image,
      localFilePath: (stickerUrl.startsWith('assets/') || stickerUrl.startsWith('http')) ? '' : stickerUrl,
      mediaUrl: stickerUrl,
      text: isGif ? 'GIF' : (stickerName?.isNotEmpty == true ? stickerName! : 'Sticker'),
      status: MessageDeliveryStatus.sending,
      timestamp: _getMonotonicTimestamp(),
      replyToMessageId: reply?.id,
      replyToText: reply?.text,
      replyToSenderName: reply?.senderName,
      reactions: const {},
      isDeleted: false,
      extraData: {
        'isSticker': true,
        'format': format,
        'isAnimated': isAnimated || isGif || isWebp,
        'width': 512,
        'height': 512,
      },
    );

    // ⚡ 0ms INSTANT VISUAL INJECTION ON SCREEN
    if (!_activeMessages.any((m) => m.id == optimisticMsg.id)) {
      _activeMessages = [..._activeMessages, optimisticMsg];
      notifyListeners();
    }

    _chatService.injectOptimisticMessageSync(canonicalId, optimisticMsg);

    unawaited(AppSoundService.playMessageSentSound());

    // 🚀 2. Enqueue in strict sequential background queue
    return _runSequentialSend(() async {
      try {
        // Finalize immediately since mediaUrl is already hosted or local asset
        await _chatService.finalizeMediaMessage(
          connectionId: canonicalId,
          messageId: optimisticMsg.id,
          mediaUrl: stickerUrl,
          localFilePath: (stickerUrl.startsWith('assets/') || stickerUrl.startsWith('http')) ? '' : stickerUrl,
          fileSizeBytes: 0,
          expiresAt: null,
          extraData: {
            'isSticker': true,
            'format': format,
            'isAnimated': isAnimated || isGif || isWebp,
            'width': 512,
            'height': 512,
          },
        );

        final idx = _activeMessages.indexWhere((m) => m.id == msgId);
        if (idx >= 0 && _activeMessages[idx].status == MessageDeliveryStatus.sending) {
          _activeMessages = List.of(_activeMessages);
          _activeMessages[idx] = _activeMessages[idx].copyWith(status: MessageDeliveryStatus.sent);
          notifyListeners();
        }

        return true;
      } catch (e) {
        debugPrint("Send sticker media error: $e");
        return false;
      }
    });
  }

  /// 🎬 Send GIF from Admin Catalog
  Future<bool> sendGifMedia({
    required String connectionId,
    required String receiverId,
    required String gifUrl,
    String? gifTitle,
  }) async {
    return sendStickerMedia(
      connectionId: connectionId,
      receiverId: receiverId,
      stickerUrl: gifUrl,
      stickerName: gifTitle ?? 'GIF',
      isAnimated: true,
    );
  }

  /// Send Multiple Images / Videos as an Album (Instant Optimistic Collage + Background Processing)
  Future<bool> sendMultipleImages({
    required String connectionId,
    required String receiverId,
    required List<String> filePaths,
    String? caption,
    int? ephemeralViewSeconds,
  }) async {
    if (_currentUser == null || isGuestUser || filePaths.isEmpty) return false;

    if (filePaths.length == 1) {
      final path = filePaths.first;
      if (_isVideoPath(path)) {
        await sendVideo(
          connectionId: connectionId,
          receiverId: receiverId,
          customFilePath: path,
          caption: caption,
          ephemeralViewSeconds: ephemeralViewSeconds,
        );
        return true;
      }
      return sendImage(
        connectionId: connectionId,
        receiverId: receiverId,
        customFilePath: path,
        caption: caption,
        ephemeralViewSeconds: ephemeralViewSeconds,
      );
    }

    try {
      final albumId = "album_${DateTime.now().millisecondsSinceEpoch}";
      final reply = _replyingToMessage;
      _replyingToMessage = null;

      final List<Map<String, dynamic>> itemsToProcess = [];

      // ⚡ 1. 0ms INSTANT OPTIMISTIC RENDERING FOR ALL ALBUM MEDIA
      for (int i = 0; i < filePaths.length; i++) {
        final path = filePaths[i];
        final file = File(path);
        if (!file.existsSync()) continue;

        final isVideo = _isVideoPath(path);
        final itemText = (i == filePaths.length - 1 &&
                caption != null &&
                caption.trim().isNotEmpty)
            ? caption.trim()
            : (isVideo ? "🎥 Video" : "📷 Photo");

        final optimisticMsg = await _chatService.addOptimisticMediaMessage(
          connectionId: connectionId,
          sender: _currentUser!,
          receiverId: receiverId,
          type: isVideo ? DirectMessageType.video : DirectMessageType.image,
          localFilePath: path,
          text: itemText,
          replyToMessageId: i == 0 ? reply?.id : null,
          replyToText: i == 0 ? reply?.text : null,
          replyToSenderName: i == 0 ? reply?.senderName : null,
          extraData: {
            'albumId': albumId,
            'albumIndex': i,
            'albumTotal': filePaths.length,
            if (caption != null && caption.trim().isNotEmpty)
              'caption': caption.trim(),
            'format': isVideo ? 'mp4' : 'webp',
          },
        );

        if (!_activeMessages.any((m) => m.id == optimisticMsg.id)) {
          _activeMessages = [..._activeMessages, optimisticMsg];
          notifyListeners();
        }

        itemsToProcess.add({
          'msgId': optimisticMsg.id,
          'filePath': path,
          'index': i,
          'isVideo': isVideo,
        });
      }

      // 🚀 2. Background Compression & Cloudflare R2 Upload for Album Items
      unawaited(() async {
        for (final item in itemsToProcess) {
          try {
            final msgId = item['msgId'] as String;
            final path = item['filePath'] as String;
            final i = item['index'] as int;
            final isVideo = item['isVideo'] as bool;
            final file = File(path);

            if (isVideo) {
              final compResult = await MediaCompressorService.compressVideo(
                inputFile: file,
              );
              final vidFile = compResult.compressedFile ?? file;
              final videoBytes = await vidFile.readAsBytes();

              // ⚡ SMART DEDUPLICATION: Check if identical video was already uploaded
              final fileHash = MediaDeduplicationService.instance.calculateHash(videoBytes);
              String? mediaUrl = await MediaDeduplicationService.instance.getExistingMediaUrl(fileHash);

              final localPath = await ChatLocalStorageService.saveMediaLocally(
                bytes: videoBytes,
                extension: '.mp4',
                type: DirectMessageType.video,
              );

              if (mediaUrl == null || mediaUrl.isEmpty) {
                final r2Result = await ChatR2StorageService.uploadChatMedia(
                  bytes: videoBytes,
                  fileName: "vid_${DateTime.now().millisecondsSinceEpoch}_$i.mp4",
                  expiryDays: 30,
                );

                if (!r2Result.success || r2Result.url == null || r2Result.url!.isEmpty) {
                  debugPrint("❌ Album video upload failed: ${r2Result.error}");
                  await _chatService.markMessageFailed(connectionId, msgId);
                  continue;
                }
                mediaUrl = r2Result.url;
                if (mediaUrl != null && mediaUrl.isNotEmpty) {
                  await MediaDeduplicationService.instance.saveMediaHash(fileHash, mediaUrl);
                }
              }

              Uint8List? thumbBytes = compResult.thumbnailBytes;
              if (thumbBytes == null) {
                final tPath = await VideoThumbnailService.instance.getThumbnail(file.path);
                if (tPath != null && File(tPath).existsSync()) {
                  thumbBytes = await File(tPath).readAsBytes();
                }
              }

              String microThumb = '';
              if (thumbBytes != null && thumbBytes.isNotEmpty) {
                try {
                  final tiny = await FlutterImageCompress.compressWithList(
                    thumbBytes,
                    minWidth: 60,
                    minHeight: 60,
                    quality: 25,
                    format: CompressFormat.jpeg,
                  );
                  if (tiny.isNotEmpty && tiny.length < 15000) {
                    microThumb = base64Encode(tiny);
                  }
                } catch (_) {
                  if (thumbBytes.length < 10000) {
                    microThumb = base64Encode(thumbBytes);
                  }
                }
              }

              await _chatService.finalizeMediaMessage(
                connectionId: connectionId,
                messageId: msgId,
                mediaUrl: mediaUrl,
                localFilePath: localPath,
                fileSizeBytes: compResult.fileSizeBytes > 0 ? compResult.fileSizeBytes : videoBytes.length,
                fileHash: fileHash,
                expiresAt: null,
                extraData: {
                  'durationSeconds': compResult.durationSeconds,
                  if (microThumb.isNotEmpty)
                    'thumb': microThumb,
                  'fileHash': fileHash,
                },
              );
            } else {
              final rawBytes = await file.readAsBytes();

              // ⚡ SMART DEDUPLICATION: Check if identical image was already uploaded
              final fileHash = MediaDeduplicationService.instance.calculateHash(rawBytes);
              String? mediaUrl = await MediaDeduplicationService.instance.getExistingMediaUrl(fileHash);

              final compressed = await ImageCompressionService.processImageForChat(
                rawBytes: rawBytes,
                targetQuality: 80,
              );
              final bytes = compressed.webpBytes;

              final localPath = await ChatLocalStorageService.saveMediaLocally(
                bytes: bytes,
                extension: '.jpg',
                type: DirectMessageType.image,
              );

              if (mediaUrl == null || mediaUrl.isEmpty) {
                final r2Result = await ChatR2StorageService.uploadChatMedia(
                  bytes: bytes,
                  fileName: "img_${DateTime.now().millisecondsSinceEpoch}_$i.jpg",
                  expiryDays: 30,
                );

                if (!r2Result.success || r2Result.url == null || r2Result.url!.isEmpty) {
                  debugPrint("❌ Album image upload failed: ${r2Result.error}");
                  await _chatService.markMessageFailed(connectionId, msgId);
                  continue;
                }
                mediaUrl = r2Result.url;
                if (mediaUrl != null && mediaUrl.isNotEmpty) {
                  await MediaDeduplicationService.instance.saveMediaHash(fileHash, mediaUrl);
                }
              }

              final finalWidth = compressed.width > 0 ? compressed.width : 800;
              final finalHeight = compressed.height > 0 ? compressed.height : 600;
              final finalRatio = (finalWidth > 0 && finalHeight > 0) ? (finalWidth / finalHeight) : 1.25;

              await _chatService.finalizeMediaMessage(
                connectionId: connectionId,
                messageId: msgId,
                mediaUrl: mediaUrl,
                localFilePath: localPath,
                fileSizeBytes: bytes.length,
                fileHash: fileHash,
                expiresAt: null,
                extraData: {
                  if (compressed.microThumbnailBase64.isNotEmpty)
                    'thumb': compressed.microThumbnailBase64,
                  'width': finalWidth,
                  'height': finalHeight,
                  'aspectRatio': finalRatio,
                  'originalSize': compressed.originalSizeBytes,
                  'compressedSize': compressed.compressedSizeBytes,
                  'fileHash': fileHash,
                },
              );
            }
          } catch (itemErr) {
            debugPrint("Album item compression/upload error: $itemErr");
            final msgId = item['msgId'] as String;
            await _chatService.markMessageFailed(connectionId, msgId);
          }
        }
      }());

      return true;
    } catch (e) {
      debugPrint("Send multiple images error: $e");
      return false;
    }
  }

  /// Pick, Validate (Max 30 mins), Compress, and Send Video (Instant Optimistic UI + Background Pipeline)
  Future<String?> sendVideo({
    required String connectionId,
    required String receiverId,
    ImageSource source = ImageSource.gallery,
    String? customFilePath,
    String? caption,
    int? ephemeralViewSeconds,
  }) async {
    if (_currentUser == null || isGuestUser) return "User not logged in";

    try {
      String? targetPath = customFilePath;
      if (targetPath == null) {
        final picked = await _picker.pickVideo(source: source);
        if (picked == null) return null;
        targetPath = picked.path;
      }

      final rawFile = File(targetPath);
      if (!rawFile.existsSync()) return "Video file not found";

      final isViewOnce = ephemeralViewSeconds != null && ephemeralViewSeconds > 0;
      final reply = _replyingToMessage;
      _replyingToMessage = null;

      // ⚡ 1. 0ms INSTANT OPTIMISTIC RENDERING ON CHAT SCREEN
      final optimisticMsg = await _chatService.addOptimisticMediaMessage(
        connectionId: connectionId,
        sender: _currentUser!,
        receiverId: receiverId,
        type: DirectMessageType.video,
        localFilePath: isViewOnce ? '' : rawFile.path,
        text: (caption != null && caption.trim().isNotEmpty)
            ? caption.trim()
            : "🎥 Video",
        replyToMessageId: reply?.id,
        replyToText: reply?.text,
        replyToSenderName: reply?.senderName,
        extraData: {
          if (caption != null && caption.trim().isNotEmpty) 'caption': caption.trim(),
          if (isViewOnce) ...{
            'isViewOnce': true,
            'viewDurationSeconds': ephemeralViewSeconds == 1 ? null : ephemeralViewSeconds,
            'viewMode': ephemeralViewSeconds == 1 ? 'view_once' : '${ephemeralViewSeconds}s',
            'isConsumed': false,
          },
        },
      );

      // ⚡ 0ms INSTANT OPTIMISTIC DISPLAY IN ACTIVE MESSAGES
      if (!_activeMessages.any((m) => m.id == optimisticMsg.id)) {
        _activeMessages = [..._activeMessages, optimisticMsg];
        notifyListeners();
      }

      _setUploadState(
        isUploading: true,
        progress: 0.15,
        statusText: isViewOnce ? 'Preparing view-once video...' : 'Compressing video...',
      );

      // 🚀 2. Background Video Compression & Upload
      unawaited(() async {
        try {
          final compResult = await MediaCompressorService.compressVideo(
            inputFile: rawFile,
          );

          final vidFile = (compResult.success && compResult.compressedFile != null)
              ? compResult.compressedFile!
              : rawFile;
          var videoBytes = await vidFile.readAsBytes();

          // 🔒 View Once E2EE: Encrypt bytes with AES-256 before uploading to Cloudflare R2
          if (isViewOnce) {
            videoBytes = ChatEncryptionService.encryptBytes(videoBytes, connectionId);
          }

          final localPath = isViewOnce
              ? null
              : await ChatLocalStorageService.saveMediaLocally(
                  bytes: videoBytes,
                  extension: '.mp4',
                  type: DirectMessageType.video,
                );

          // ⚡ SMART DEDUPLICATION: Only for non-view-once
          final fileHash = MediaDeduplicationService.instance.calculateHash(videoBytes);
          String? mediaUrl;
          if (!isViewOnce) {
            mediaUrl = await MediaDeduplicationService.instance.getExistingMediaUrl(fileHash);
          }

          if (mediaUrl == null || mediaUrl.isEmpty) {
            _setUploadState(
              isUploading: true,
              progress: 0.55,
              statusText: isViewOnce ? 'Encrypting & uploading video...' : 'Uploading video...',
            );

            final r2Result = await ChatR2StorageService.uploadChatMedia(
              bytes: videoBytes,
              fileName: isViewOnce
                  ? "e2ee_vo_vid_${DateTime.now().millisecondsSinceEpoch}.bin"
                  : "vid_${DateTime.now().millisecondsSinceEpoch}.mp4",
              expiryDays: isViewOnce ? 7 : 30,
            );

            // 🛡️ Ensure media was uploaded successfully before sending
            if (!r2Result.success || r2Result.url == null || r2Result.url!.isEmpty) {
              debugPrint("❌ Background video upload failed: ${r2Result.error}");
              _setUploadState(isUploading: false);
              await _chatService.markMessageFailed(connectionId, optimisticMsg.id);
              return;
            }

            mediaUrl = r2Result.url;
            if (!isViewOnce && mediaUrl != null && mediaUrl.isNotEmpty) {
              await MediaDeduplicationService.instance.saveMediaHash(fileHash, mediaUrl);
            }
          } else {
            debugPrint("⚡ [Deduplication] Reusing existing video URL for hash $fileHash (0ms upload!)");
          }

          _setUploadState(
            isUploading: true,
            progress: 0.90,
            statusText: 'Finalizing...',
          );

          // For view once, do not attach microThumb to prevent video content leaking on bubble
          String microThumb = '';
          if (!isViewOnce) {
            Uint8List? thumbBytes = compResult.thumbnailBytes;
            if (thumbBytes == null) {
              final tPath = await VideoThumbnailService.instance.getThumbnail(rawFile.path);
              if (tPath != null && File(tPath).existsSync()) {
                thumbBytes = await File(tPath).readAsBytes();
              }
            }

            // Micro-thumbnail generation (< 5KB) to prevent WebSocket frame explosion
            if (thumbBytes != null && thumbBytes.isNotEmpty) {
              try {
                final tiny = await FlutterImageCompress.compressWithList(
                  thumbBytes,
                  minWidth: 60,
                  minHeight: 60,
                  quality: 25,
                  format: CompressFormat.jpeg,
                );
                if (tiny.isNotEmpty && tiny.length < 15000) {
                  microThumb = base64Encode(tiny);
                }
              } catch (_) {
                if (thumbBytes.length < 10000) {
                  microThumb = base64Encode(thumbBytes);
                }
              }
            }
          }

          // 🚀 3. ONLY SEND TO PEER AFTER CONFIRMED UPLOAD / REUSED DEDUP URL
          await _chatService.finalizeMediaMessage(
            connectionId: connectionId,
            messageId: optimisticMsg.id,
            mediaUrl: mediaUrl,
            localFilePath: localPath ?? '',
            fileSizeBytes: compResult.fileSizeBytes > 0 ? compResult.fileSizeBytes : videoBytes.length,
            fileHash: fileHash,
            expiresAt: null,
            extraData: {
              'durationSeconds': compResult.durationSeconds,
              if (microThumb.isNotEmpty && !isViewOnce)
                'thumb': microThumb,
              'fileHash': fileHash,
              if (caption != null && caption.trim().isNotEmpty) 'caption': caption.trim(),
              if (isViewOnce) ...{
                'isViewOnce': true,
                'viewDurationSeconds': ephemeralViewSeconds == 1 ? null : ephemeralViewSeconds,
                'viewMode': ephemeralViewSeconds == 1 ? 'view_once' : '${ephemeralViewSeconds}s',
                'isConsumed': false,
                'isEncrypted': true,
              },
            },
          );

          _setUploadState(isUploading: false, progress: 1.0, statusText: '');
        } catch (vidErr) {
          debugPrint("Background video process error: $vidErr");
          _setUploadState(isUploading: false);
          await _chatService.markMessageFailed(connectionId, optimisticMsg.id);
        }
      }());

      return null;
    } catch (e) {
      debugPrint("Send video error: $e");
      _setUploadState(isUploading: false);
      return e.toString();
    }
  }

  /// Send Voice Note / Audio Message (Instant Optimistic UI + Background Pipeline)
  Future<bool> sendAudioMessage({
    required String connectionId,
    required String receiverId,
    required List<int> audioBytes,
    required int durationSeconds,
    String? caption,
  }) async {
    if (_currentUser == null || isGuestUser || audioBytes.isEmpty) return false;

    try {
      final uint8Bytes = Uint8List.fromList(audioBytes);

      final localPath = await ChatLocalStorageService.saveMediaLocally(
        bytes: uint8Bytes,
        extension: '.m4a',
        type: DirectMessageType.audio,
      );

      final reply = _replyingToMessage;
      _replyingToMessage = null;

      final trimmedCaption = caption?.trim();
      final messageText = (trimmedCaption != null && trimmedCaption.isNotEmpty)
          ? trimmedCaption
          : "🎙️ Voice Message (${durationSeconds}s)";

      // ⚡ 1. 0ms INSTANT OPTIMISTIC RENDERING ON CHAT SCREEN
      final optimisticMsg = await _chatService.addOptimisticMediaMessage(
        connectionId: connectionId,
        sender: _currentUser!,
        receiverId: receiverId,
        type: DirectMessageType.audio,
        localFilePath: localPath,
        text: messageText,
        replyToMessageId: reply?.id,
        replyToText: reply?.text,
        replyToSenderName: reply?.senderName,
        extraData: {
          'durationSeconds': durationSeconds,
          if (trimmedCaption != null && trimmedCaption.isNotEmpty) 'caption': trimmedCaption,
        },
      );

      // ⚡ 0ms INSTANT OPTIMISTIC DISPLAY IN ACTIVE MESSAGES
      if (!_activeMessages.any((m) => m.id == optimisticMsg.id)) {
        _activeMessages = [..._activeMessages, optimisticMsg];
        notifyListeners();
      }

      // 🚀 2. Background Upload & Finalize
      unawaited(() async {
        try {
          final r2Result = await ChatR2StorageService.uploadChatMedia(
            bytes: uint8Bytes,
            fileName: "aud_${DateTime.now().millisecondsSinceEpoch}.m4a",
          );

          if (!r2Result.success || r2Result.url == null || r2Result.url!.isEmpty) {
            debugPrint("❌ Audio upload failed: ${r2Result.error}");
            await _chatService.markMessageFailed(connectionId, optimisticMsg.id);
            return;
          }

          await _chatService.finalizeMediaMessage(
            connectionId: connectionId,
            messageId: optimisticMsg.id,
            mediaUrl: r2Result.url,
            localFilePath: localPath,
            fileSizeBytes: audioBytes.length,
            expiresAt: null,
            extraData: {
              'durationSeconds': durationSeconds,
              if (trimmedCaption != null && trimmedCaption.isNotEmpty) 'caption': trimmedCaption,
            },
          );
        } catch (audErr) {
          debugPrint("Background audio upload error: $audErr");
          await _chatService.markMessageFailed(connectionId, optimisticMsg.id);
        }
      }());

      return true;
    } catch (e) {
      debugPrint("sendAudioMessage error: $e");
      return false;
    }
  }

  /// 🔄 Retry uploading and sending a failed media message
  Future<void> retryMediaUpload({
    required String connectionId,
    required String messageId,
  }) async {
    final messages = _activeMessages;
    final idx = messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;
    final msg = messages[idx];
    if (msg.localFilePath == null || !File(msg.localFilePath!).existsSync()) {
      debugPrint("Cannot retry: local file does not exist at ${msg.localFilePath}");
      return;
    }

    // Reset status to sending
    final retryingMsg = msg.copyWith(status: MessageDeliveryStatus.sending);
    await _chatService.updateOptimisticMessage(connectionId, retryingMsg);

    if (msg.type == DirectMessageType.image) {
      final file = File(msg.localFilePath!);
      _setUploadState(
        isUploading: true,
        progress: 0.20,
        statusText: 'Retrying image upload...',
      );

      unawaited(() async {
        try {
          final rawBytes = await file.readAsBytes();
          final compressed = await ImageCompressionService.processImageForChat(
            rawBytes: rawBytes,
            targetQuality: 80,
          );
          final bytes = compressed.webpBytes;

          _setUploadState(
            isUploading: true,
            progress: 0.60,
            statusText: 'Uploading image...',
          );

          final r2Result = await ChatR2StorageService.uploadChatMedia(
            bytes: bytes,
            fileName: "img_${DateTime.now().millisecondsSinceEpoch}.jpg",
            expiryDays: 30,
          );

          if (!r2Result.success || r2Result.url == null || r2Result.url!.isEmpty) {
            _setUploadState(isUploading: false);
            await _chatService.markMessageFailed(connectionId, messageId);
            return;
          }

          final finalWidth = compressed.width > 0 ? compressed.width : 800;
          final finalHeight = compressed.height > 0 ? compressed.height : 600;
          final finalRatio = (finalWidth > 0 && finalHeight > 0) ? (finalWidth / finalHeight) : 1.25;

          await _chatService.finalizeMediaMessage(
            connectionId: connectionId,
            messageId: messageId,
            mediaUrl: r2Result.url,
            localFilePath: msg.localFilePath!,
            fileSizeBytes: bytes.length,
            extraData: {
              if (compressed.microThumbnailBase64.isNotEmpty)
                'thumb': compressed.microThumbnailBase64,
              'width': finalWidth,
              'height': finalHeight,
              'aspectRatio': finalRatio,
              'originalSize': compressed.originalSizeBytes,
              'compressedSize': compressed.compressedSizeBytes,
            },
          );

          _setUploadState(isUploading: false, progress: 1.0, statusText: '');
        } catch (e) {
          debugPrint("Retry image error: $e");
          _setUploadState(isUploading: false);
          await _chatService.markMessageFailed(connectionId, messageId);
        }
      }());
    } else if (msg.type == DirectMessageType.video) {
      final rawFile = File(msg.localFilePath!);
      _setUploadState(
        isUploading: true,
        progress: 0.20,
        statusText: 'Retrying video upload...',
      );

      unawaited(() async {
        try {
          final compResult = await MediaCompressorService.compressVideo(
            inputFile: rawFile,
          );
          final vidFile = compResult.compressedFile ?? rawFile;
          final videoBytes = await vidFile.readAsBytes();

          _setUploadState(
            isUploading: true,
            progress: 0.60,
            statusText: 'Uploading video...',
          );

          final r2Result = await ChatR2StorageService.uploadChatMedia(
            bytes: videoBytes,
            fileName: "vid_${DateTime.now().millisecondsSinceEpoch}.mp4",
          );

          if (!r2Result.success || r2Result.url == null || r2Result.url!.isEmpty) {
            _setUploadState(isUploading: false);
            await _chatService.markMessageFailed(connectionId, messageId);
            return;
          }

          Uint8List? thumbBytes = compResult.thumbnailBytes;
          if (thumbBytes == null) {
            final tPath = await VideoThumbnailService.instance.getThumbnail(rawFile.path);
            if (tPath != null && File(tPath).existsSync()) {
              thumbBytes = await File(tPath).readAsBytes();
            }
          }

          String microThumb = '';
          if (thumbBytes != null && thumbBytes.isNotEmpty) {
            try {
              final tiny = await FlutterImageCompress.compressWithList(
                thumbBytes,
                minWidth: 60,
                minHeight: 60,
                quality: 25,
                format: CompressFormat.jpeg,
              );
              if (tiny.isNotEmpty && tiny.length < 15000) {
                microThumb = base64Encode(tiny);
              }
            } catch (_) {}
          }

          await _chatService.finalizeMediaMessage(
            connectionId: connectionId,
            messageId: messageId,
            mediaUrl: r2Result.url,
            localFilePath: msg.localFilePath!,
            fileSizeBytes: compResult.fileSizeBytes > 0 ? compResult.fileSizeBytes : videoBytes.length,
            extraData: {
              'durationSeconds': compResult.durationSeconds,
              if (microThumb.isNotEmpty) 'thumb': microThumb,
            },
          );

          _setUploadState(isUploading: false, progress: 1.0, statusText: '');
        } catch (e) {
          debugPrint("Retry video error: $e");
          _setUploadState(isUploading: false);
          await _chatService.markMessageFailed(connectionId, messageId);
        }
      }());
    }
  }

  /// Set Disappearing Messages duration
  Future<void> setDisappearingMessages(String connectionId, int hours) async {
    await _chatService.setDisappearingTimer(
      connectionId: connectionId,
      timerHours: hours,
    );
    notifyListeners();
  }

  /// Block a user / contact
  Future<bool> blockUser({
    required String connectionId,
    required String otherUid,
    String otherName = '',
    String otherPhoto = '',
  }) async {
    if (_currentUser == null || isGuestUser) return false;
    final conn = _connections.where((c) => c.connectionId == connectionId).firstOrNull;
    final name = otherName.isNotEmpty
        ? otherName
        : (conn != null ? conn.getOtherUserName(_currentUser!.uid) : 'User');
    final photo = otherPhoto.isNotEmpty
        ? otherPhoto
        : (conn != null ? conn.getOtherUserPhoto(_currentUser!.uid) : '');

    final res = await _chatService.blockUser(
      currentUser: _currentUser!,
      connectionId: connectionId,
      targetUserId: otherUid,
      targetUserName: name,
      targetUserPhoto: photo,
    );
    if (res != null) {
      notifyListeners();
      return true;
    }
    return false;
  }

  /// Unblock a user / contact
  Future<bool> unblockUser({
    required String connectionId,
    required String otherUid,
  }) async {
    if (_currentUser == null || isGuestUser) return false;
    final res = await _chatService.unblockUser(
      currentUser: _currentUser!,
      connectionId: connectionId,
      targetUserId: otherUid,
    );
    if (res != null) {
      notifyListeners();
      return true;
    }
    return false;
  }

  @override
  void dispose() {
    ChatPrivacyService.instance.removeListener(_onPrivacySettingChanged);
    _connectionsSubscription?.cancel();
    _messagesSubscription?.cancel();
    super.dispose();
  }
}
