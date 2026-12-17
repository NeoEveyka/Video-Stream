import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/direct_chat_message_model.dart';
import '../models/user_model.dart';
import '../utils/constants.dart';
import 'cloudflare_auth_service.dart';

/// Central Realtime Engine communicating directly with the Go High-Speed Server
/// Handles:
/// 1. Encrypted 1-to-1 Chat transfer (Zero permanent server database storage)
/// 2. Store-and-Forward offline queue delivery
/// 3. WebRTC Audio & Video call signaling
/// 4. Watch Party Room synchronization & mesh WebRTC signaling
/// 5. 6-digit peer connect codes
class GoRelayService {
  static final GoRelayService instance = GoRelayService._internal();
  GoRelayService._internal();

  /// Callback dispatched when an offline outbox message is successfully transmitted
  static void Function(String chatId, String messageId)? onOutboxMessageFlushed;

  WebSocket? _socket;
  UserModel? _currentUser;
  bool _isConnecting = false;
  bool _isDisposed = false;
  bool _isBackgroundPaused = false;
  Timer? _reconnectTimer;
  Timer? _heartbeatTimer;

  int _reconnectBackoffSeconds = 5;

  final ValueNotifier<bool> isConnectedNotifier = ValueNotifier<bool>(false);
  bool get isConnected => isConnectedNotifier.value;
  bool get isBackgroundPaused => _isBackgroundPaused;
  UserModel? get currentUser => _currentUser;

  // Event Streams
  final _chatMessageController = StreamController<DirectChatMessageModel>.broadcast();
  final _offlineDeliveredController = StreamController<List<DirectChatMessageModel>>.broadcast();
  final _messageStatusController = StreamController<Map<String, dynamic>>.broadcast();
  final _presenceController = StreamController<Map<String, dynamic>>.broadcast();
  final _callSignalController = StreamController<Map<String, dynamic>>.broadcast();
  final _partyEventController = StreamController<Map<String, dynamic>>.broadcast();

  Stream<DirectChatMessageModel> get chatMessageStream => _chatMessageController.stream;
  Stream<List<DirectChatMessageModel>> get offlineMessagesDeliveredStream => _offlineDeliveredController.stream;
  Stream<Map<String, dynamic>> get messageStatusStream => _messageStatusController.stream;
  Stream<Map<String, dynamic>> get presenceStream => _presenceController.stream;
  Stream<Map<String, dynamic>> get callSignalStream => _callSignalController.stream;
  Stream<Map<String, dynamic>> get partyEventStream => _partyEventController.stream;

  /// Connect or re-authenticate current user to Go Realtime Server
  Future<void> connect(UserModel user) async {
    _currentUser = user;
    _isDisposed = false;
    _isBackgroundPaused = false;
    _reconnectBackoffSeconds = 5;
    await _establishSocketConnection();
  }

  /// Update active current user in Go Realtime Server
  void updateCurrentUser(UserModel user) {
    _currentUser = user;
  }

  /// Disconnect socket permanently (logout/dispose)
  void disconnect() {
    _isDisposed = true;
    _isBackgroundPaused = false;
    _reconnectTimer?.cancel();
    _heartbeatTimer?.cancel();
    _socket?.close();
    _socket = null;
    _currentUser = null;
    isConnectedNotifier.value = false;
  }

  /// Temporarily pause socket when app goes to background / closes
  void pauseConnection() {
    _isBackgroundPaused = true;
    _reconnectTimer?.cancel();
    _heartbeatTimer?.cancel();
    _socket?.close();
    _socket = null;
    isConnectedNotifier.value = false;
  }

  Future<void> _establishSocketConnection() async {
    if (kIsWeb) return; // dart:io WebSocket is unsupported on Flutter Web
    if (_currentUser == null || _isConnecting || _isDisposed || _isBackgroundPaused) return;
    final jwtToken = CloudflareAuthService.instance.jwtToken;
    if (jwtToken == null || jwtToken.isEmpty) {
      debugPrint("⚠️ GoRelayService: skipping WebSocket connect without authenticated JWT.");
      return;
    }
    _isConnecting = true;

    try {
      _socket?.close();
      _socket = null;

      // Candidate WebSocket endpoints
      final candidateBases = <String>[
        AppConstants.goBackendUrl,
      ];

      for (final rawBase in candidateBases) {
        try {
          String base = rawBase.trim();
          if (base.isEmpty) continue;
          if (base.startsWith("http://")) {
            base = base.replaceFirst("http://", "ws://");
          } else if (base.startsWith("https://")) {
            base = base.replaceFirst("https://", "wss://");
          } else if (!base.startsWith("ws://") && !base.startsWith("wss://")) {
            base = "ws://$base";
          }

          final baseUri = Uri.parse(base);
          final wsPath = baseUri.path.endsWith('/')
              ? '${baseUri.path}ws'
              : '${baseUri.path}/ws';
          final uri = baseUri.replace(
            path: wsPath,
            queryParameters: {
              'token': jwtToken,
              'userId': _currentUser!.uid,
              'userName': _currentUser!.displayName,
            },
          );

          _socket = await WebSocket.connect(
            uri.toString(),
            headers: {
              'Authorization': 'Bearer $jwtToken',
            },
          ).timeout(const Duration(seconds: 4));
          _socket?.pingInterval = const Duration(seconds: 25);

          isConnectedNotifier.value = true;
          _isConnecting = false;
          _reconnectBackoffSeconds = 5;
          debugPrint("✅ Connected to Go Realtime Server at $base");
          _flushOutbox();
          break;
        } catch (_) {
          // Graceful silent fallback to cloud Firebase channels
        }
      }

      if (_socket == null) {
        throw Exception("Go Realtime Server unavailable. Falling back to Cloud Services.");
      }

      _startHeartbeat();

      _socket!.listen(
        _onMessageReceived,
        onDone: _onSocketClosed,
        onError: (err) {
          _onSocketClosed();
        },
        cancelOnError: true,
      );
    } catch (_) {
      _isConnecting = false;
      isConnectedNotifier.value = false;
      _scheduleReconnect();
    }
  }

  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      if (isConnected && _socket != null) {
        try {
          _socket?.add(jsonEncode({
            'event': 'ping',
            'senderId': _currentUser?.uid,
            'timestamp': DateTime.now().millisecondsSinceEpoch,
          }));
        } catch (_) {}
      }
    });
  }

  void _onSocketClosed() {
    isConnectedNotifier.value = false;
    _heartbeatTimer?.cancel();
    if (!_isDisposed && !_isBackgroundPaused) {
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    _reconnectTimer?.cancel();
    if (_isDisposed || _isBackgroundPaused) return;
    final delay = _reconnectBackoffSeconds;
    // Exponential backoff up to 60s
    _reconnectBackoffSeconds = (_reconnectBackoffSeconds * 2).clamp(5, 60);
    _reconnectTimer = Timer(Duration(seconds: delay), () {
      if (!_isDisposed && !_isBackgroundPaused) {
        _establishSocketConnection();
      }
    });
  }

  /// Reconnect to Go Realtime Server immediately (resets backoff and connects without delay)
  void reconnectImmediately() {
    if (_isDisposed || _currentUser == null) return;
    _isBackgroundPaused = false;
    _reconnectTimer?.cancel();
    _reconnectBackoffSeconds = 5;
    if (!isConnected && !_isConnecting) {
      _establishSocketConnection();
    }
  }

  void _onMessageReceived(dynamic data) {
    try {
      final rawStr = data is String ? data : utf8.decode(data as List<int>);
      // May contain multiple newline-delimited frames
      final lines = rawStr.split('\n');
      for (final line in lines) {
        if (line.trim().isEmpty) continue;
        final map = jsonDecode(line) as Map<String, dynamic>;
        final event = map['event'] as String? ?? '';
        final payload = map['payload'];

        switch (event) {
          case 'chat_message':
            if (payload is Map) {
              final chatMsg = DirectChatMessageModel.fromMap(
                Map<String, dynamic>.from(payload),
                payload['id']?.toString() ?? '',
              );
              _chatMessageController.add(chatMsg);
            }
            break;

          case 'offline_messages_delivered':
            if (payload is List) {
              final list = payload.map((item) {
                final m = Map<String, dynamic>.from(item as Map);

                // Normalize field aliases (Go server may serialize with different key names)
                if (m['text'] == null || m['text'].toString().isEmpty) {
                  m['text'] = m['content'] ?? m['message'] ??
                      m['encrypted_text'] ?? m['encryptedText'] ?? '';
                }
                if (m['timestamp'] == null) {
                  m['timestamp'] = m['createdAt'] ?? m['created_at'] ??
                      m['sent_at'] ?? m['sentAt'] ??
                      DateTime.now().millisecondsSinceEpoch;
                }
                if (m['chatId'] == null || m['chatId'].toString().isEmpty) {
                  m['chatId'] = m['chat_id'] ?? m['connectionId'] ??
                      m['connection_id'] ?? '';
                }
                if ((m['chatId'] == null || m['chatId'].toString().isEmpty)) {
                  final sid = m['senderId']?.toString() ?? m['sender_id']?.toString() ?? '';
                  final rid = m['receiverId']?.toString() ?? m['recipient_id']?.toString() ?? m['receiver_id']?.toString() ?? '';
                  if (sid.isNotEmpty && rid.isNotEmpty) {
                    final ids = [sid, rid]..sort();
                    m['chatId'] = '${ids[0]}_${ids[1]}';
                  }
                }
                if (m['receiverId'] == null || m['receiverId'].toString().isEmpty) {
                  m['receiverId'] = m['recipient_id'] ?? m['receiver_id'] ?? m['recipientId'] ?? '';
                }
                if (m['mediaUrl'] == null || m['mediaUrl'].toString().isEmpty) {
                  m['mediaUrl'] = m['media_url'] ?? m['url'] ?? '';
                }
                if (m['type'] == null || m['type'].toString().isEmpty) {
                  m['type'] = m['messageType'] ?? m['message_type'] ?? 'text';
                }

                return DirectChatMessageModel.fromMap(m, m['id']?.toString() ?? '');
              }).toList();
              _offlineDeliveredController.add(list);
            }
            break;

          case 'message_sent':
          case 'message_delivered':
          case 'message_read':
          case 'user_typing':
          case 'delete_message':
          case 'toggle_reaction':
          case 'disappearing_timer':
          case 'user_blocked':
          case 'user_unblocked':
          case 'user_profile_updated':
            if (payload is Map) {
              final statusData = Map<String, dynamic>.from(payload);
              statusData['event'] = event;
              if (map['senderId'] != null) statusData['senderId'] = map['senderId'];
              _messageStatusController.add(statusData);
            }
            break;

          case 'user_presence':
            if (payload is Map) {
              final presenceData = Map<String, dynamic>.from(payload);
              if (map['senderId'] != null) presenceData['senderId'] = map['senderId'];
              _presenceController.add(presenceData);
            }
            break;

          case 'call_offer':
          case 'call_answer':
          case 'call_candidate':
          case 'call_ringing':
          case 'call_reject':
          case 'call_end':
          case 'call_busy':
          case 'call_media_state':
          case 'call_request_offer':
            _callSignalController.add(map);
            break;

          case 'party_join':
          case 'party_leave':
          case 'party_sync_action':
          case 'party_chat_message':
          case 'party_mesh_signal':
          case 'party_participants_update':
          case 'party_user_left':
            _partyEventController.add(map);
            break;

          case 'pong':
            // Heartbeat response
            break;

          default:
            if (event.startsWith('call_')) {
              _callSignalController.add(map);
              break;
            }
            debugPrint("Unhandled Go Realtime event: $event");
        }
      }
    } catch (e) {
      debugPrint("Error parsing Go Realtime packet: $e");
    }
  }

  // ── Outbox Buffer for Instant Reliability ─────────────────────────────────
  final List<DirectChatMessageModel> _outboxQueue = [];

  void _flushOutbox() {
    if (_socket == null || !isConnected || _outboxQueue.isEmpty) return;
    debugPrint("🚀 Flushing ${_outboxQueue.length} pending messages from outbox over WebSocket...");
    final pending = List<DirectChatMessageModel>.from(_outboxQueue);
    _outboxQueue.clear();
    for (final msg in pending) {
      final sent = sendChatMessage(msg);
      if (sent) {
        onOutboxMessageFlushed?.call(msg.chatId, msg.id);
      }
    }
  }

  // ── Send Operations ─────────────────────────────────────────────────────────

  /// Send an encrypted chat message over Go WebSocket at lightning speed
  bool sendChatMessage(DirectChatMessageModel msg) {
    if (_socket == null || !isConnected) {
      debugPrint("Go WebSocket offline, buffering message in outbox: ${msg.id}");
      if (!_outboxQueue.any((m) => m.id == msg.id)) {
        _outboxQueue.add(msg);
      }
      if (!_isConnecting && !_isDisposed && _currentUser != null) {
        _establishSocketConnection();
      }
      return false;
    }
    final envelope = {
      'event': 'chat_message',
      'senderId': msg.senderId,
      'targetId': msg.recipientId,
      'timestamp': msg.createdAt.millisecondsSinceEpoch,
      'payload': msg.toMap(),
    };
    return _sendEnvelope(envelope);
  }

  /// Send message status update (delivered, read, user_typing) over Go WebSocket
  void sendMessageStatus(String event, Map<String, dynamic> payload, {required String targetId}) {
    final envelope = {
      'event': event,
      'senderId': _currentUser?.uid,
      'targetId': targetId,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'payload': payload,
    };
    _sendEnvelope(envelope);
  }

  /// Send presence status (online/offline) to a target user or broadcast
  void sendPresenceStatus({required String targetId, required bool isOnline, DateTime? lastSeen}) {
    final envelope = {
      'event': 'user_presence',
      'senderId': _currentUser?.uid,
      'targetId': targetId,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'payload': {
        'userId': _currentUser?.uid,
        'isOnline': isOnline,
        'lastSeen': isOnline ? 0 : (lastSeen?.millisecondsSinceEpoch ?? (lastSeen == null ? 0 : DateTime.now().millisecondsSinceEpoch)),
      },
    };
    _sendEnvelope(envelope);
  }

  /// Broadcast profile updates (Display Name / Photo URL) over WebSocket to all peers
  void broadcastProfileUpdate({required String userId, String? displayName, String? photoUrl}) {
    final payload = {
      'userId': userId,
      'displayName': displayName,
      'photoUrl': photoUrl,
    };
    // 1. Universal broadcast to all chat peers / contacts
    final broadcastEnvelope = {
      'event': 'user_profile_updated',
      'senderId': userId,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'payload': payload,
    };
    _sendEnvelope(broadcastEnvelope);

    // 2. Targeted sync to all other active devices of the SAME user (Phone <-> PC live sync)
    final selfSyncEnvelope = {
      'event': 'user_profile_updated',
      'senderId': userId,
      'targetId': userId,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'payload': payload,
    };
    _sendEnvelope(selfSyncEnvelope);
  }

  /// Query presence status for a target user from Go Server
  void queryPresence({required String targetId}) {
    final envelope = {
      'event': 'presence_query',
      'senderId': _currentUser?.uid,
      'targetId': targetId,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'payload': {
        'userId': targetId,
      },
    };
    _sendEnvelope(envelope);
  }

  /// Send WebRTC call signaling (Offer, Answer, Candidate, Ringing, End)
  void sendCallSignal(String event, Map<String, dynamic> signalPayload, {required String targetId}) {
    final envelope = {
      'event': event,
      'senderId': _currentUser?.uid,
      'targetId': targetId,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'payload': signalPayload,
    };
    _sendEnvelope(envelope);
  }

  /// Send Watch Party event (Sync action, Join, Leave, Mesh signaling)
  void sendPartyEvent(String event, String roomId, dynamic payload, {String? targetId}) {
    final envelope = {
      'event': event,
      'roomId': roomId,
      'senderId': _currentUser?.uid,
      'targetId': targetId,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'payload': payload,
    };
    _sendEnvelope(envelope);
  }

  /// 📲 Register Cloud Messaging Framework (CMF / FCM) Push Token with Go Server
  void registerCmfToken(String userId, String token) {
    final envelope = {
      'event': 'register_cmf_token',
      'senderId': userId,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'payload': {
        'userId': userId,
        'cmfToken': token,
        'platform': !kIsWeb && Platform.isAndroid ? 'android' : (!kIsWeb && Platform.isIOS ? 'ios' : 'client'),
      },
    };
    _sendEnvelope(envelope);
  }

  /// 🚀 Dispatch CMF Push Notification to a user via Go Server
  void sendPushNotification({
    required String targetUserId,
    required String title,
    required String body,
    required Map<String, dynamic> data,
  }) {
    final envelope = {
      'event': 'dispatch_push',
      'senderId': _currentUser?.uid,
      'targetId': targetUserId,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'payload': {
        'title': title,
        'body': body,
        'data': data,
      },
    };
    _sendEnvelope(envelope);
  }

  bool _sendEnvelope(Map<String, dynamic> envelope) {
    try {
      if (_socket != null) {
        _socket!.add(jsonEncode(envelope));
        return true;
      }
    } catch (e) {
      debugPrint("Send Go envelope error: $e");
    }
    return false;
  }

  // ── REST Discovery APIs for 6-Digit Connect Codes ───────────────────────────

  /// Generate or retrieve 6-digit Connect Code for User via Go Server
  Future<String?> generateConnectCode(UserModel user) async {
    try {
      final base = AppConstants.goBackendUrl.trim();
      final url = Uri.parse("$base/api/connect/generate");
      final resp = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'userId': user.uid,
          'userName': user.displayName,
          'userPhoto': user.photoUrl,
        }),
      ).timeout(const Duration(seconds: 6));

      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        return data['code']?.toString();
      }
    } catch (e) {
      debugPrint("generateConnectCode HTTP error: $e");
    }
    return null;
  }

  /// Resolve a 6-digit code to user info via Go Server
  Future<Map<String, dynamic>?> resolveConnectCode(String code) async {
    try {
      final base = AppConstants.goBackendUrl.trim();
      final url = Uri.parse("$base/api/connect/resolve?code=$code");
      final resp = await http.get(url).timeout(const Duration(seconds: 6));

      if (resp.statusCode == 200) {
        return jsonDecode(resp.body) as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint("resolveConnectCode HTTP error: $e");
    }
    return null;
  }
}
