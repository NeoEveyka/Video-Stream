import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_model.dart';
import '../models/watch_party_room_model.dart';
import '../models/watch_party_message_model.dart';
import '../models/watch_party_participant_model.dart';
import '../utils/constants.dart';
import 'go_relay_service.dart';
import 'url_extractor_service.dart';

/// Watch Party Service communicating directly with Go Realtime Relay
/// High-performance, zero Firebase dependencies, memory-leak free & optimized
class WatchPartyService {
  final GoRelayService _relay = GoRelayService.instance;
  final http.Client _httpClient = http.Client();

  // In-memory Room, Participant, and Message caches
  final Map<String, WatchPartyRoomModel> _rooms = {};
  final Map<String, List<WatchPartyParticipantModel>> _participants = {};
  final Map<String, List<WatchPartyMessageModel>> _messages = {};

  // Broadcast StreamControllers with safe lifecycle
  final Map<String, StreamController<WatchPartyRoomModel?>> _roomControllers = {};
  final Map<String, StreamController<List<WatchPartyParticipantModel>>> _participantsControllers = {};
  final Map<String, StreamController<List<WatchPartyMessageModel>>> _messagesControllers = {};

  // Public and Recent Parties
  final List<WatchPartyRoomModel> _publicParties = [];
  final List<WatchPartyRoomModel> _recentParties = [];
  final StreamController<List<WatchPartyRoomModel>> _publicPartiesController = StreamController<List<WatchPartyRoomModel>>.broadcast();
  final StreamController<List<WatchPartyRoomModel>> _recentPartiesController = StreamController<List<WatchPartyRoomModel>>.broadcast();

  List<WatchPartyRoomModel> get publicParties => List.unmodifiable(_publicParties);
  List<WatchPartyRoomModel> get recentParties => List.unmodifiable(_recentParties);
  Stream<List<WatchPartyRoomModel>> get publicPartiesStream => _publicPartiesController.stream;
  Stream<List<WatchPartyRoomModel>> get recentPartiesStream => _recentPartiesController.stream;

  StreamSubscription? _partyEventSubscription;
  Future<void>? _activeRefreshFuture;
  static const int _maxMessagesPerRoom = 120;
  static const String _recentPartiesKey = 'cnevoz_recent_watch_parties';

  WatchPartyService() {
    _initParties();
    _listenToPartyEvents();
  }

  void _safeAdd<T>(StreamController<T>? controller, T event) {
    if (controller != null && !controller.isClosed) {
      controller.add(event);
    }
  }

  void _listenToPartyEvents() {
    _partyEventSubscription = _relay.partyEventStream.listen(
      (packet) {
        try {
          final event = packet['event'] as String? ?? '';
          final roomId = packet['roomId'] as String? ?? '';
          final payload = packet['payload'];
          final senderId = packet['senderId'] as String? ?? '';

          if (roomId.isEmpty && event != 'party_active_list') return;

          switch (event) {
            case 'party_active_list':
              if (payload is List) {
                _publicParties.clear();
                for (final item in payload) {
                  if (item is Map) {
                    final r = WatchPartyRoomModel.fromMap(
                      Map<String, dynamic>.from(item),
                      item['roomId']?.toString() ?? item['id']?.toString() ?? '',
                    );
                    if (!r.isPrivate && r.status == 'active' && !_isDummyOrMockParty(r)) {
                      _publicParties.add(r);
                    }
                  }
                }
                _safeAdd(_publicPartiesController, List.of(_publicParties));
              }
              break;

            case 'party_created':
              if (payload is Map) {
                final m = Map<String, dynamic>.from(payload);
                final r = WatchPartyRoomModel.fromMap(m, m['roomId']?.toString() ?? m['id']?.toString() ?? '');
                if (!r.isPrivate && r.status == 'active' && !_isDummyOrMockParty(r)) {
                  _publicParties.removeWhere((p) => p.roomId == r.roomId || p.roomCode == r.roomCode);
                  _publicParties.insert(0, r);
                  _safeAdd(_publicPartiesController, List.of(_publicParties));
                }
              }
              break;

            case 'party_ended':
              final targetRoomId = (payload is Map ? payload['roomId']?.toString() : null) ?? roomId;
              if (targetRoomId.isNotEmpty) {
                _publicParties.removeWhere((r) => r.roomId == targetRoomId);
                _safeAdd(_publicPartiesController, List.of(_publicParties));
                final r = _rooms[targetRoomId];
                if (r != null) {
                  final ended = r.copyWith(status: 'ended');
                  _rooms[targetRoomId] = ended;
                  _safeAdd(_getRoomController(targetRoomId), ended);
                }
                for (int i = 0; i < _recentParties.length; i++) {
                  if (_recentParties[i].roomId == targetRoomId) {
                    _recentParties[i] = _recentParties[i].copyWith(status: 'ended');
                  }
                }
                _safeAdd(_recentPartiesController, List.of(_recentParties));
                _saveParties();
              }
              break;

            case 'party_sync_action':
              if (payload is Map) {
                final actionMap = Map<String, dynamic>.from(payload);
                final action = actionMap['action'] as String? ?? '';

                // Handle Host Grant / Revoke Playback Control
                if (action == 'grant_control' || action == 'revoke_control') {
                  final targetId = actionMap['targetUserId'] as String? ?? '';
                  final canCtrl = action == 'grant_control';
                  if (targetId.isNotEmpty) {
                    final currentParts = _participants[roomId] ?? [];
                    final updatedParts = currentParts.map((p) {
                      if (p.uid == targetId) {
                        return p.copyWith(canControl: canCtrl);
                      }
                      return p;
                    }).toList();
                    _participants[roomId] = updatedParts;
                    _safeAdd(_getParticipantsController(roomId), List.of(updatedParts));
                  }
                  break;
                }

                // Handle Host Ending Room for everyone
                if (action == 'end_room') {
                  final room = _rooms[roomId];
                  if (room != null) {
                    final ended = room.copyWith(status: 'ended');
                    _rooms[roomId] = ended;
                    _safeAdd(_getRoomController(roomId), ended);
                  }
                  _publicParties.removeWhere((r) => r.roomId == roomId);
                  _safeAdd(_publicPartiesController, List.of(_publicParties));
                  for (int i = 0; i < _recentParties.length; i++) {
                    if (_recentParties[i].roomId == roomId) {
                      _recentParties[i] = _recentParties[i].copyWith(status: 'ended');
                    }
                  }
                  _safeAdd(_recentPartiesController, List.of(_recentParties));
                  _saveParties();
                  break;
                }

                // Handle Host Kicking a Participant
                if (action == 'kick_user') {
                  final targetId = actionMap['targetUserId'] as String? ?? '';
                  if (targetId.isNotEmpty) {
                    final parts = _participants[roomId] ?? [];
                    parts.removeWhere((p) => p.uid == targetId);
                    _participants[roomId] = parts;
                    _safeAdd(_getParticipantsController(roomId), List.of(parts));
                  }
                  break;
                }

                // Handle Participant State Change (Mute, Video, Speaking)
                if (action == 'state_change') {
                  final targetId = actionMap['userId'] as String? ?? senderId;
                  final isMuted = actionMap['isAudioMuted'] as bool?;
                  final isVideoOff = actionMap['isVideoOff'] as bool?;
                  final isSpeaking = actionMap['isSpeaking'] as bool?;
                  if (targetId.isNotEmpty) {
                    final currentParts = _participants[roomId] ?? [];
                    final updatedParts = currentParts.map((p) {
                      if (p.uid == targetId) {
                        return p.copyWith(
                          isMuted: isMuted ?? p.isMuted,
                          isVideoOff: isVideoOff ?? p.isVideoOff,
                          isSpeaking: isSpeaking ?? p.isSpeaking,
                        );
                      }
                      return p;
                    }).toList();
                    _participants[roomId] = updatedParts;
                    _safeAdd(_getParticipantsController(roomId), List.of(updatedParts));
                  }
                  break;
                }

                final room = _rooms[roomId];
                final incomingVideoUrl = actionMap['videoUrl'] as String?;
                final incomingVideoTitle = actionMap['videoTitle'] as String?;
                final incomingVideoType = actionMap['videoType'] as String?;
                final incomingIsPlaying = actionMap['isPlaying'] as bool?;
                final incomingPos = (actionMap['positionSeconds'] as num?)?.toDouble();

                final baseRoom = room ?? WatchPartyRoomModel(
                  roomId: roomId,
                  roomCode: roomId.replaceFirst('party_', ''),
                  hostId: senderId,
                  hostName: 'Host',
                  participantCount: 2,
                  status: 'active',
                  videoTitle: incomingVideoTitle ?? 'Live Watch Party',
                  originalUrl: incomingVideoUrl ?? '',
                  playableUrl: incomingVideoUrl ?? '',
                  videoType: incomingVideoType ?? 'direct',
                  isPlaying: incomingIsPlaying ?? true,
                  currentPositionSeconds: incomingPos ?? 0.0,
                  lastActionTimestamp: DateTime.now().millisecondsSinceEpoch,
                  lastUpdatedBy: senderId,
                  createdAt: DateTime.now(),
                );

                final updated = baseRoom.copyWith(
                  isPlaying: incomingIsPlaying ?? baseRoom.isPlaying,
                  currentPositionSeconds: incomingPos ?? baseRoom.currentPositionSeconds,
                  lastActionTimestamp: DateTime.now().millisecondsSinceEpoch,
                  lastUpdatedBy: senderId,
                  playableUrl: (incomingVideoUrl != null && incomingVideoUrl.isNotEmpty) ? incomingVideoUrl : baseRoom.playableUrl,
                  videoTitle: (incomingVideoTitle != null && incomingVideoTitle.isNotEmpty) ? incomingVideoTitle : baseRoom.videoTitle,
                  videoType: (incomingVideoType != null && incomingVideoType.isNotEmpty) ? incomingVideoType : baseRoom.videoType,
                );
                _rooms[roomId] = updated;
                _safeAdd(_getRoomController(roomId), updated);
              }
              break;

            case 'party_participants_update':
              if (payload is List) {
                final list = payload.map((p) {
                  final m = Map<String, dynamic>.from(p as Map);
                  return WatchPartyParticipantModel.fromMap(m, m['userId'] ?? m['uid'] ?? '');
                }).toList();
                _participants[roomId] = list;
                _safeAdd(_getParticipantsController(roomId), list);

                final room = _rooms[roomId];
                if (room != null) {
                  _rooms[roomId] = room.copyWith(participantCount: list.length);
                  _safeAdd(_getRoomController(roomId), _rooms[roomId]);
                }

                // Sync viewer numbers in real-time across lobby and recents
                for (int i = 0; i < _publicParties.length; i++) {
                  if (_publicParties[i].roomId == roomId) {
                    _publicParties[i] = _publicParties[i].copyWith(participantCount: list.length);
                  }
                }
                _safeAdd(_publicPartiesController, List.of(_publicParties));
                for (int i = 0; i < _recentParties.length; i++) {
                  if (_recentParties[i].roomId == roomId) {
                    _recentParties[i] = _recentParties[i].copyWith(participantCount: list.length);
                  }
                }
                _safeAdd(_recentPartiesController, List.of(_recentParties));
              }
              break;

            case 'party_chat_message':
              if (payload is Map) {
                final m = Map<String, dynamic>.from(payload);
                final msgId = m['id'] as String? ?? "${DateTime.now().millisecondsSinceEpoch}";
                final senderUid = m['senderId'] as String? ?? senderId;
                final text = m['text'] as String? ?? '';
                final msgType = m['type'] == 'reaction' ? MessageType.reaction : MessageType.chat;

                final current = _messages.putIfAbsent(roomId, () => []);

                // Strict deduplication: ignore if already added (optimistic local or duplicate echo)
                final isDuplicate = current.any((existing) =>
                    existing.id == msgId ||
                    (existing.senderId == senderUid &&
                     existing.text == text &&
                     DateTime.now().difference(existing.timestamp).inSeconds.abs() < 2));

                if (!isDuplicate) {
                  final msg = WatchPartyMessageModel(
                    id: msgId,
                    senderId: senderUid,
                    senderName: m['senderName'] ?? 'Member',
                    senderPhoto: m['senderPhoto'] ?? '',
                    text: text,
                    type: msgType,
                    timestamp: DateTime.now(),
                  );
                  current.add(msg);
                  if (current.length > _maxMessagesPerRoom) {
                    current.removeRange(0, current.length - _maxMessagesPerRoom);
                  }
                  _safeAdd(_getMessagesController(roomId), List.of(current));
                }
              }
              break;

            case 'party_user_left':
              final parts = _participants[roomId] ?? [];
              parts.removeWhere((p) => p.uid == senderId);
              _participants[roomId] = parts;
              _safeAdd(_getParticipantsController(roomId), List.of(parts));
              break;
          }
        } catch (e) {
          debugPrint("WatchPartyService party event parse error: $e");
        }
      },
      onError: (err) {
        debugPrint("WatchPartyService party event stream error: $err");
      },
    );
  }

  StreamController<WatchPartyRoomModel?> _getRoomController(String roomId) {
    return _roomControllers.putIfAbsent(roomId, () => StreamController<WatchPartyRoomModel?>.broadcast());
  }

  StreamController<List<WatchPartyParticipantModel>> _getParticipantsController(String roomId) {
    return _participantsControllers.putIfAbsent(roomId, () => StreamController<List<WatchPartyParticipantModel>>.broadcast());
  }

  StreamController<List<WatchPartyMessageModel>> _getMessagesController(String roomId) {
    return _messagesControllers.putIfAbsent(roomId, () => StreamController<List<WatchPartyMessageModel>>.broadcast());
  }

  /// Detect and eliminate any legacy fake / seeded test parties
  bool _isDummyOrMockParty(WatchPartyRoomModel r) {
    final title = r.videoTitle.toLowerCase().trim();
    final host = r.hostName.toLowerCase().trim();
    return title.contains('a love so beautiful') ||
        title.contains('money heist') ||
        host == 'rahul' ||
        host == 'sneha' ||
        r.hostId.startsWith('seed_') ||
        r.roomId.startsWith('seed_') ||
        r.hostId == 'host_unknown' ||
        r.roomCode == '123456';
  }

  Future<void> _initParties() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // Clean out any legacy saved public parties (public rooms are strictly live)
      await prefs.remove('cnevoz_public_watch_parties');
      _publicParties.clear();

      // Load user's recent parties and strictly purge any fake/dummy data
      final recentJson = prefs.getString(_recentPartiesKey);
      if (recentJson != null && recentJson.isNotEmpty) {
        final List decoded = jsonDecode(recentJson);
        _recentParties.clear();
        for (final item in decoded) {
          final r = WatchPartyRoomModel.fromMap(Map<String, dynamic>.from(item), item['roomId'] ?? '');
          if (!_isDummyOrMockParty(r)) {
            _recentParties.add(r);
          }
        }
        await prefs.setString(_recentPartiesKey, jsonEncode(_recentParties.take(15).map((e) => e.toMap()).toList()));
      }
    } catch (_) {}

    _safeAdd(_recentPartiesController, List.of(_recentParties));
    _safeAdd(_publicPartiesController, List.of(_publicParties));

    refreshParties();
  }

  Future<void> _saveParties() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cleanRecent = _recentParties.where((r) => !_isDummyOrMockParty(r)).take(15).map((e) => e.toMap()).toList();
      await prefs.setString(_recentPartiesKey, jsonEncode(cleanRecent));
    } catch (_) {}
  }

  String _generateRoomCode() {
    final random = Random();
    return (100000 + random.nextInt(900000)).toString();
  }

  /// Create a new Watch Party Room via Go Relay with Systematic Public/Private & Password Protection
  Future<WatchPartyRoomModel> createRoom({
    required UserModel hostUser,
    required String rawUrl,
    String? directPlayableUrl,
    String customTitle = '',
    double initialPositionSeconds = 0.0,
    bool initialIsPlaying = true,
    bool isPrivate = false,
    String password = '',
    int maxParticipants = 20,
    bool allowChat = true,
    bool allowReactions = true,
    bool onlyHostCanControl = false,
    String videoCategory = 'Movie',
    String videoThumbnail = '',
    String videoDuration = '',
    String videoDescription = '',
    String? customRoomCode,
  }) async {
    final roomCode = (customRoomCode != null && customRoomCode.trim().isNotEmpty)
        ? customRoomCode.trim()
        : _generateRoomCode();
    final roomId = "party_$roomCode";

    String playableUrl = (directPlayableUrl != null && directPlayableUrl.trim().isNotEmpty)
        ? directPlayableUrl.trim()
        : rawUrl;
    String finalTitle = customTitle.isNotEmpty ? customTitle : 'Watch Party Stream';
    String videoType = 'direct';

    final lower = playableUrl.toLowerCase();
    final rawLower = rawUrl.toLowerCase();
    if (rawLower.contains('youtube.com') || rawLower.contains('youtu.be') || lower.contains('youtube.com') || lower.contains('youtu.be')) {
      videoType = 'youtube';
      playableUrl = rawUrl;
    } else if (lower.contains('.m3u8') || lower.contains('hls') || lower.contains('mpegurl')) {
      videoType = 'hls';
    } else if (lower.contains('.mp4')) {
      videoType = 'mp4';
    } else if (directPlayableUrl == null || directPlayableUrl.trim().isEmpty) {
      try {
        final extraction = await UrlExtractorService.extractMediaUrl(rawUrl).timeout(const Duration(seconds: 4));
        if (extraction.success && extraction.hasDirectStream && extraction.extractedMp4Url != null) {
          playableUrl = extraction.extractedMp4Url!;
          if (extraction.title != null && extraction.title!.isNotEmpty && customTitle.isEmpty) {
            finalTitle = extraction.title!;
          }
          videoType = (playableUrl.toLowerCase().contains('.m3u8') || playableUrl.toLowerCase().contains('hls')) ? 'hls' : 'mp4';
        }
      } catch (_) {
        // Fallback directly to rawUrl if extraction times out or fails
        playableUrl = rawUrl;
      }
    }

    final newRoom = WatchPartyRoomModel(
      roomId: roomId,
      roomCode: roomCode,
      hostId: hostUser.uid,
      hostName: hostUser.displayName.isNotEmpty ? hostUser.displayName : 'Host',
      hostPhoto: hostUser.photoUrl,
      participantCount: 1,
      status: 'active',
      videoTitle: finalTitle,
      originalUrl: rawUrl,
      playableUrl: playableUrl,
      headers: const {},
      videoType: videoType,
      isPlaying: initialIsPlaying,
      currentPositionSeconds: initialPositionSeconds,
      lastActionTimestamp: DateTime.now().millisecondsSinceEpoch,
      lastUpdatedBy: hostUser.uid,
      createdAt: DateTime.now(),
      isAudioCallActive: true,
      isVideoCallActive: false,
      isPrivate: isPrivate,
      password: password.trim(),
      maxParticipants: maxParticipants,
      allowChat: allowChat,
      allowReactions: allowReactions,
      onlyHostCanControl: onlyHostCanControl,
      videoCategory: videoCategory,
      videoThumbnail: videoThumbnail,
      videoDuration: videoDuration,
      videoDescription: videoDescription,
    );

    _rooms[roomId] = newRoom;
    _safeAdd(_getRoomController(roomId), newRoom);

    // Save to Recent and Public Parties
    _recentParties.removeWhere((r) => r.roomId == roomId || r.roomCode == roomCode);
    _recentParties.insert(0, newRoom);
    _safeAdd(_recentPartiesController, List.of(_recentParties));

    if (!isPrivate) {
      _publicParties.removeWhere((r) => r.roomId == roomId || r.roomCode == roomCode);
      _publicParties.insert(0, newRoom);
      _safeAdd(_publicPartiesController, List.of(_publicParties));
    }
    _saveParties();

    // Add host participant with full control (Mic and Video default OFF)
    final hostP = WatchPartyParticipantModel(
      uid: hostUser.uid,
      displayName: hostUser.displayName.isNotEmpty ? hostUser.displayName : 'Host',
      photoUrl: hostUser.photoUrl,
      role: 'host',
      canControl: true,
      isMuted: true,
      isVideoOff: true,
      isSpeaking: false,
      isOnline: true,
      joinedAt: DateTime.now(),
    );
    _participants[roomId] = [hostP];
    _safeAdd(_getParticipantsController(roomId), [hostP]);

    // Send Join to Go Hub with full video state so server caches it for new joiners
    _relay.sendPartyEvent('party_join', roomId, {
      'userId': hostUser.uid,
      'userName': hostUser.displayName,
      'userPhoto': hostUser.photoUrl,
      'isHost': true,
      'canControl': true,
      'joinedAt': DateTime.now().millisecondsSinceEpoch,
      'videoUrl': playableUrl,
      'videoTitle': finalTitle,
      'videoType': videoType,
      'videoCategory': videoCategory,
      'videoThumbnail': videoThumbnail,
      'videoDuration': videoDuration,
      'videoDescription': videoDescription,
      'isPlaying': initialIsPlaying,
      'positionSeconds': initialPositionSeconds,
      'isPrivate': isPrivate,
      'password': password.trim(),
      'maxParticipants': maxParticipants,
      'allowChat': allowChat,
      'allowReactions': allowReactions,
      'onlyHostCanControl': onlyHostCanControl,
    });

    // If public party, broadcast party_created to Go Realtime Hub so all active apps see it live
    if (!isPrivate) {
      _relay.sendPartyEvent('party_created', roomId, newRoom.toMap());
    }

    // Also broadcast initial sync action so any listening clients align
    _relay.sendPartyEvent('party_sync_action', roomId, {
      'action': 'change_video',
      'isPlaying': initialIsPlaying,
      'positionSeconds': initialPositionSeconds,
      'videoUrl': playableUrl,
      'videoTitle': finalTitle,
      'videoType': videoType,
      'senderId': hostUser.uid,
      'senderName': hostUser.displayName,
    });

    return newRoom;
  }

  /// Join Room by 6-digit Code (With Password Verification for Private Parties)
  Future<WatchPartyRoomModel?> joinRoomByCode({
    required String roomCode,
    required UserModel guestUser,
    String? providedPassword,
  }) async {
    final cleanCode = roomCode.trim();

    // 1. Search cached room by code
    WatchPartyRoomModel? foundRoom;
    for (final r in _rooms.values) {
      if (r.roomCode == cleanCode) {
        foundRoom = r;
        break;
      }
    }
    if (foundRoom == null) {
      for (final r in _publicParties) {
        if (r.roomCode == cleanCode) {
          foundRoom = r;
          break;
        }
      }
    }
    if (foundRoom == null) {
      for (final r in _recentParties) {
        if (r.roomCode == cleanCode) {
          foundRoom = r;
          break;
        }
      }
    }

    // 2. Query Go server HTTP endpoint if room wasn't cached in memory
    if (foundRoom == null) {
      final candidateBases = [
        AppConstants.goBackendUrl,
        AppConstants.renderBackendUrl,
      ];
      for (final base in candidateBases) {
        try {
          final uri = Uri.parse('${base.replaceAll(RegExp(r'/+$'), '')}/api/party/resolve?code=$cleanCode');
          final resp = await _httpClient.get(uri).timeout(const Duration(seconds: 4));
          if (resp.statusCode == 200) {
            final data = jsonDecode(resp.body);
            if (data is Map && data['room'] is Map) {
              foundRoom = WatchPartyRoomModel.fromMap(
                Map<String, dynamic>.from(data['room'] as Map),
                data['room']['roomId']?.toString() ?? '',
              );
              break;
            }
          }
        } catch (_) {}
      }
    }

    if (foundRoom != null && foundRoom.status == 'ended') {
      throw Exception("ROOM_ENDED");
    }

    // 3. Verify Password if the room is private and password-protected
    if (foundRoom != null && foundRoom.isPrivate && foundRoom.password.isNotEmpty) {
      final inputPass = (providedPassword ?? '').trim();
      if (inputPass.isEmpty) {
        throw Exception("PASSWORD_REQUIRED");
      }
      if (inputPass != foundRoom.password.trim()) {
        throw Exception("INCORRECT_PASSWORD");
      }
    }

    final roomId = foundRoom?.roomId ?? "party_$cleanCode";
    final room = foundRoom ?? WatchPartyRoomModel(
      roomId: roomId,
      roomCode: cleanCode,
      hostId: 'host',
      hostName: 'Host',
      participantCount: 2,
      status: 'active',
      videoTitle: 'Live Watch Party',
      originalUrl: '',
      playableUrl: '',
      videoType: 'direct',
      isPlaying: true,
      currentPositionSeconds: 0.0,
      lastActionTimestamp: DateTime.now().millisecondsSinceEpoch,
      lastUpdatedBy: guestUser.uid,
      createdAt: DateTime.now(),
    );

    _rooms[roomId] = room;
    _safeAdd(_getRoomController(roomId), room);

    // Save to user's recent parties
    _recentParties.removeWhere((r) => r.roomId == roomId || r.roomCode == cleanCode);
    _recentParties.insert(0, room);
    _safeAdd(_recentPartiesController, List.of(_recentParties));
    _saveParties();

    // Send Join to Go Hub
    _relay.sendPartyEvent('party_join', roomId, {
      'userId': guestUser.uid,
      'userName': guestUser.displayName,
      'userPhoto': guestUser.photoUrl,
      'isHost': false,
      'joinedAt': DateTime.now().millisecondsSinceEpoch,
    });

    return room;
  }

  /// Update Participant Voice/Camera State
  Future<void> updateParticipantState(
    String roomId,
    String userId, {
    bool? isMuted,
    bool? isVideoOff,
    bool? isOnline,
  }) async {
    _relay.sendPartyEvent('party_sync_action', roomId, {
      'action': 'state_change',
      'userId': userId,
      'isAudioMuted': isMuted,
      'isVideoOff': isVideoOff,
    });
  }

  /// Update Playback Action (Play / Pause / Seek)
  Future<void> updatePlaybackState({
    required String roomId,
    required bool isPlaying,
    required double positionSeconds,
    required String userId,
  }) async {
    _relay.sendPartyEvent('party_sync_action', roomId, {
      'action': isPlaying ? 'play' : 'pause',
      'isPlaying': isPlaying,
      'positionSeconds': positionSeconds,
      'senderId': userId,
    });

    final room = _rooms[roomId];
    if (room != null) {
      final updated = room.copyWith(
        isPlaying: isPlaying,
        currentPositionSeconds: positionSeconds,
        lastActionTimestamp: DateTime.now().millisecondsSinceEpoch,
        lastUpdatedBy: userId,
      );
      _rooms[roomId] = updated;
      _safeAdd(_getRoomController(roomId), updated);
    }
  }

  /// Change playing video in the room
  Future<void> changeVideo({
    required String roomId,
    required String rawUrl,
    required String userId,
    String customTitle = '',
  }) async {
    _relay.sendPartyEvent('party_sync_action', roomId, {
      'action': 'change_video',
      'videoUrl': rawUrl,
      'videoTitle': customTitle,
      'senderId': userId,
      'isPlaying': true,
      'positionSeconds': 0.0,
    });
  }

  /// Quick update of working direct playable URL
  Future<void> updatePlayableUrl({
    required String roomId,
    required String playableUrl,
    String videoType = 'direct',
  }) async {
    _relay.sendPartyEvent('party_sync_action', roomId, {
      'action': 'update_url',
      'videoUrl': playableUrl,
      'videoType': videoType,
    });
  }

  /// Send Message in Watch Party Chat
  Future<void> sendMessage({
    required String roomId,
    required UserModel sender,
    required String text,
    MessageType type = MessageType.chat,
  }) async {
    final msgId = "msg_${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(999999)}";
    final msg = WatchPartyMessageModel(
      id: msgId,
      senderId: sender.uid,
      senderName: sender.displayName,
      senderPhoto: sender.photoUrl,
      text: text,
      type: type,
      timestamp: DateTime.now(),
    );

    final current = _messages.putIfAbsent(roomId, () => []);
    if (!current.any((e) => e.id == msgId)) {
      current.add(msg);
      if (current.length > _maxMessagesPerRoom) {
        current.removeRange(0, current.length - _maxMessagesPerRoom);
      }
      _safeAdd(_getMessagesController(roomId), List.of(current));
    }

    _relay.sendPartyEvent('party_chat_message', roomId, {
      'id': msgId,
      'senderId': sender.uid,
      'senderName': sender.displayName,
      'senderPhoto': sender.photoUrl,
      'text': text,
      'type': type == MessageType.reaction ? 'reaction' : 'chat',
    });
  }

  /// Host: Kick a participant from the room
  Future<void> hostKickParticipant({
    required String roomId,
    required String participantId,
    required String participantName,
    required UserModel hostUser,
  }) async {
    _relay.sendPartyEvent('party_sync_action', roomId, {
      'action': 'kick_user',
      'targetUserId': participantId,
      'targetUserName': participantName,
      'senderId': hostUser.uid,
    });
    _relay.sendPartyEvent('party_leave', roomId, {
      'targetId': participantId,
      'userId': participantId,
      'kicked': true,
    });
    final parts = _participants[roomId] ?? [];
    parts.removeWhere((p) => p.uid == participantId);
    _participants[roomId] = parts;
    _safeAdd(_getParticipantsController(roomId), List.of(parts));
  }

  /// Host: Grant or Revoke playback control permission for a member
  Future<void> hostToggleMemberControl({
    required String roomId,
    required String targetUserId,
    required bool canControl,
    required UserModel hostUser,
  }) async {
    _relay.sendPartyEvent('party_sync_action', roomId, {
      'action': canControl ? 'grant_control' : 'revoke_control',
      'targetUserId': targetUserId,
      'canControl': canControl,
      'senderId': hostUser.uid,
      'senderName': hostUser.displayName,
    });

    final currentList = _participants[roomId] ?? [];
    final updatedList = currentList.map((p) {
      if (p.uid == targetUserId) {
        return p.copyWith(canControl: canControl);
      }
      return p;
    }).toList();
    _participants[roomId] = updatedList;
    _safeAdd(_getParticipantsController(roomId), List.of(updatedList));
  }

  /// Host: Mute/Unmute a participant's microphone
  Future<void> hostMuteParticipantMic({
    required String roomId,
    required String participantId,
    required bool isMuted,
  }) async {
    _relay.sendPartyEvent('party_sync_action', roomId, {
      'action': 'state_change',
      'userId': participantId,
      'isAudioMuted': isMuted,
    });
  }

  /// Host: Turn Off/On a participant's camera
  Future<void> hostMuteParticipantCamera({
    required String roomId,
    required String participantId,
    required bool isVideoOff,
  }) async {
    _relay.sendPartyEvent('party_sync_action', roomId, {
      'action': 'state_change',
      'userId': participantId,
      'isVideoOff': isVideoOff,
    });
  }

  /// Host: Mute all non-host participants at once
  Future<void> hostMuteAllParticipants({
    required String roomId,
    required String hostId,
    bool muteMic = true,
    bool muteVideo = false,
  }) async {
    final currentList = _participants[roomId] ?? [];
    for (final p in currentList) {
      if (p.uid != hostId) {
        _relay.sendPartyEvent('party_sync_action', roomId, {
          'action': 'state_change',
          'userId': p.uid,
          if (muteMic) 'isAudioMuted': true,
          if (muteVideo) 'isVideoOff': true,
        });
      }
    }
  }

  /// Leave or Close Room
  Future<void> leaveOrEndRoom({
    required String roomId,
    required String userId,
    required bool isHost,
  }) async {
    if (isHost) {
      _relay.sendPartyEvent('party_sync_action', roomId, {
        'action': 'end_room',
        'senderId': userId,
      });
      _relay.sendPartyEvent('party_ended', roomId, {
        'roomId': roomId,
        'senderId': userId,
      });
      _publicParties.removeWhere((r) => r.roomId == roomId);
      _safeAdd(_publicPartiesController, List.of(_publicParties));
      final room = _rooms[roomId];
      if (room != null) {
        final ended = room.copyWith(status: 'ended');
        _rooms[roomId] = ended;
        _safeAdd(_getRoomController(roomId), ended);
      }
      for (int i = 0; i < _recentParties.length; i++) {
        if (_recentParties[i].roomId == roomId) {
          _recentParties[i] = _recentParties[i].copyWith(status: 'ended');
        }
      }
      _safeAdd(_recentPartiesController, List.of(_recentParties));
      _saveParties();
    }
    _relay.sendPartyEvent('party_leave', roomId, {
      'userId': userId,
      'isHost': isHost,
    });

    // Cleanup controllers and memory caches for ended rooms
    if (isHost) {
      cleanupRoom(roomId);
    }
  }

  /// Cleanup inactive room controllers and memory caches to prevent leaks
  void cleanupRoom(String roomId) {
    _rooms.remove(roomId);
    _participants.remove(roomId);
    _messages.remove(roomId);

    final rCtrl = _roomControllers.remove(roomId);
    if (rCtrl != null && !rCtrl.isClosed) {
      rCtrl.close();
    }
    final pCtrl = _participantsControllers.remove(roomId);
    if (pCtrl != null && !pCtrl.isClosed) {
      pCtrl.close();
    }
    final mCtrl = _messagesControllers.remove(roomId);
    if (mCtrl != null && !mCtrl.isClosed) {
      mCtrl.close();
    }
  }

  /// Stream Room Details in Realtime with Immediate State Replay
  Stream<WatchPartyRoomModel?> streamRoom(String roomId) {
    final ctrl = _getRoomController(roomId);
    if (_rooms.containsKey(roomId)) {
      scheduleMicrotask(() {
        if (!ctrl.isClosed && _rooms.containsKey(roomId)) {
          ctrl.add(_rooms[roomId]);
        }
      });
    }
    return ctrl.stream;
  }

  /// Stream Group Participants in Realtime with Immediate State Replay
  Stream<List<WatchPartyParticipantModel>> streamParticipants(String roomId) {
    final ctrl = _getParticipantsController(roomId);
    if (_participants.containsKey(roomId)) {
      scheduleMicrotask(() {
        if (!ctrl.isClosed && _participants.containsKey(roomId)) {
          ctrl.add(List.of(_participants[roomId]!));
        }
      });
    }
    return ctrl.stream;
  }

  /// Stream Room Messages in Realtime with Immediate State Replay
  Stream<List<WatchPartyMessageModel>> streamMessages(String roomId) {
    final ctrl = _getMessagesController(roomId);
    if (_messages.containsKey(roomId)) {
      scheduleMicrotask(() {
        if (!ctrl.isClosed && _messages.containsKey(roomId)) {
          ctrl.add(List.of(_messages[roomId]!));
        }
      });
    }
    return ctrl.stream;
  }

  /// Refresh only currently active rooms from server & websocket (throttled)
  Future<void> refreshParties() async {
    if (_activeRefreshFuture != null) return _activeRefreshFuture!;

    _activeRefreshFuture = _performRefreshParties();
    try {
      await _activeRefreshFuture;
    } finally {
      _activeRefreshFuture = null;
    }
  }

  Future<void> _performRefreshParties() async {
    // 1. Query Go server via WebSocket
    _relay.sendPartyEvent('party_query_active', 'lobby', {});

    // 2. Query Go server via HTTP endpoint
    final candidateBases = [
      AppConstants.goBackendUrl,
      AppConstants.renderBackendUrl,
    ];
    for (final base in candidateBases) {
      try {
        final uri = Uri.parse('${base.replaceAll(RegExp(r'/+$'), '')}/api/party/active');
        final resp = await _httpClient.get(uri).timeout(const Duration(seconds: 4));
        if (resp.statusCode == 200) {
          final data = jsonDecode(resp.body);
          if (data is Map && data['rooms'] is List) {
            final list = data['rooms'] as List;
            _publicParties.clear();
            for (final item in list) {
              if (item is Map) {
                final r = WatchPartyRoomModel.fromMap(
                  Map<String, dynamic>.from(item),
                  item['roomId']?.toString() ?? item['id']?.toString() ?? '',
                );
                if (!r.isPrivate && r.status == 'active' && !_isDummyOrMockParty(r)) {
                  _publicParties.add(r);
                }
              }
            }
            _safeAdd(_publicPartiesController, List.of(_publicParties));
            return;
          }
        }
      } catch (_) {}
    }

    // Prune any ended, private or dummy rooms from memory
    _publicParties.removeWhere((p) => p.status == 'ended' || p.isPrivate || _isDummyOrMockParty(p));
    _safeAdd(_publicPartiesController, List.of(_publicParties));
  }

  void dispose() {
    _partyEventSubscription?.cancel();
    _httpClient.close();
    _publicPartiesController.close();
    _recentPartiesController.close();
    for (final c in _roomControllers.values) {
      if (!c.isClosed) c.close();
    }
    for (final c in _participantsControllers.values) {
      if (!c.isClosed) c.close();
    }
    for (final c in _messagesControllers.values) {
      if (!c.isClosed) c.close();
    }
    _roomControllers.clear();
    _participantsControllers.clear();
    _messagesControllers.clear();
  }
}
