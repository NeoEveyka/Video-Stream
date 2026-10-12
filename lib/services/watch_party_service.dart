import 'dart:async';
import 'dart:math';
import '../models/user_model.dart';
import '../models/watch_party_room_model.dart';
import '../models/watch_party_message_model.dart';
import '../models/watch_party_participant_model.dart';
import 'go_relay_service.dart';
import 'url_extractor_service.dart';

/// Watch Party Service communicating directly with Go Realtime Relay
/// Zero Firebase dependencies!
class WatchPartyService {
  final GoRelayService _relay = GoRelayService.instance;

  final Map<String, WatchPartyRoomModel> _rooms = {};
  final Map<String, List<WatchPartyParticipantModel>> _participants = {};
  final Map<String, List<WatchPartyMessageModel>> _messages = {};

  final Map<String, StreamController<WatchPartyRoomModel?>> _roomControllers = {};
  final Map<String, StreamController<List<WatchPartyParticipantModel>>> _participantsControllers = {};
  final Map<String, StreamController<List<WatchPartyMessageModel>>> _messagesControllers = {};

  StreamSubscription? _partyEventSubscription;

  WatchPartyService() {
    _listenToPartyEvents();
  }

  void _listenToPartyEvents() {
    _partyEventSubscription = _relay.partyEventStream.listen((packet) {
      final event = packet['event'] as String? ?? '';
      final roomId = packet['roomId'] as String? ?? '';
      final payload = packet['payload'];
      final senderId = packet['senderId'] as String? ?? '';

      if (roomId.isEmpty) return;

      switch (event) {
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
                _getParticipantsController(roomId).add(List.from(updatedParts));
              }
              break;
            }

            // Handle Host Ending Room for everyone
            if (action == 'end_room') {
              final room = _rooms[roomId];
              if (room != null) {
                final ended = room.copyWith(status: 'ended');
                _rooms[roomId] = ended;
                _getRoomController(roomId).add(ended);
              }
              break;
            }

            // Handle Host Kicking a Participant
            if (action == 'kick_user') {
              final targetId = actionMap['targetUserId'] as String? ?? '';
              if (targetId.isNotEmpty) {
                final parts = _participants[roomId] ?? [];
                parts.removeWhere((p) => p.uid == targetId);
                _participants[roomId] = parts;
                _getParticipantsController(roomId).add(List.from(parts));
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
                _getParticipantsController(roomId).add(List.from(updatedParts));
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
            _getRoomController(roomId).add(updated);
          }
          break;

        case 'party_participants_update':
          if (payload is List) {
            final list = payload.map((p) {
              final m = Map<String, dynamic>.from(p as Map);
              return WatchPartyParticipantModel.fromMap(m, m['userId'] ?? m['uid'] ?? '');
            }).toList();
            _participants[roomId] = list;
            _getParticipantsController(roomId).add(list);

            final room = _rooms[roomId];
            if (room != null) {
              _rooms[roomId] = room.copyWith(participantCount: list.length);
              _getRoomController(roomId).add(_rooms[roomId]);
            }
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
              _getMessagesController(roomId).add(List.from(current));
            }
          }
          break;

        case 'party_user_left':
          final parts = _participants[roomId] ?? [];
          parts.removeWhere((p) => p.uid == senderId);
          _participants[roomId] = parts;
          _getParticipantsController(roomId).add(List.from(parts));
          break;
      }
    });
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

  String _generateRoomCode() {
    final random = Random();
    return (100000 + random.nextInt(900000)).toString();
  }

  /// Create a new Watch Party Room via Go Relay
  Future<WatchPartyRoomModel> createRoom({
    required UserModel hostUser,
    required String rawUrl,
    String customTitle = '',
    double initialPositionSeconds = 0.0,
    bool initialIsPlaying = true,
  }) async {
    final roomCode = _generateRoomCode();
    final roomId = "party_$roomCode";

    String playableUrl = rawUrl;
    String finalTitle = customTitle.isNotEmpty ? customTitle : 'Watch Party Stream';
    String videoType = 'direct';

    final lower = rawUrl.toLowerCase();
    if (lower.contains('youtube.com') || lower.contains('youtu.be')) {
      videoType = 'youtube';
      playableUrl = rawUrl;
    } else if (lower.contains('.mp4') || lower.contains('.m3u8')) {
      videoType = lower.contains('.m3u8') ? 'hls' : 'mp4';
      playableUrl = rawUrl;
    } else {
      try {
        final extraction = await UrlExtractorService.extractMediaUrl(rawUrl).timeout(const Duration(seconds: 8));
        if (extraction.success && extraction.hasDirectStream && extraction.extractedMp4Url != null) {
          playableUrl = extraction.extractedMp4Url!;
          if (extraction.title != null && extraction.title!.isNotEmpty && customTitle.isEmpty) {
            finalTitle = extraction.title!;
          }
          videoType = (playableUrl.toLowerCase().contains('.m3u8') || playableUrl.toLowerCase().contains('hls')) ? 'hls' : 'mp4';
        }
      } catch (_) {}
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
    );

    _rooms[roomId] = newRoom;
    _getRoomController(roomId).add(newRoom);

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
    _getParticipantsController(roomId).add([hostP]);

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
      'isPlaying': initialIsPlaying,
      'positionSeconds': initialPositionSeconds,
    });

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

  /// Join Room by 6-digit Code
  Future<WatchPartyRoomModel?> joinRoomByCode({
    required String roomCode,
    required UserModel guestUser,
  }) async {
    final cleanCode = roomCode.trim();
    // Search cached room by code or create joined reference
    WatchPartyRoomModel? foundRoom;
    for (final r in _rooms.values) {
      if (r.roomCode == cleanCode) {
        foundRoom = r;
        break;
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
    _getRoomController(roomId).add(room);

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
      _getRoomController(roomId).add(updated);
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
      _getMessagesController(roomId).add(List.from(current));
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
    _getParticipantsController(roomId).add(List.from(parts));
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
    _getParticipantsController(roomId).add(List.from(updatedList));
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
      final room = _rooms[roomId];
      if (room != null) {
        final ended = room.copyWith(status: 'ended');
        _rooms[roomId] = ended;
        _getRoomController(roomId).add(ended);
      }
    }
    _relay.sendPartyEvent('party_leave', roomId, {
      'userId': userId,
      'isHost': isHost,
    });
  }

  /// Stream Room Details in Realtime
  Stream<WatchPartyRoomModel?> streamRoom(String roomId) {
    return _getRoomController(roomId).stream;
  }

  /// Stream Group Participants in Realtime
  Stream<List<WatchPartyParticipantModel>> streamParticipants(String roomId) {
    return _getParticipantsController(roomId).stream;
  }

  /// Stream Room Messages in Realtime
  Stream<List<WatchPartyMessageModel>> streamMessages(String roomId) {
    return _getMessagesController(roomId).stream;
  }

  void dispose() {
    _partyEventSubscription?.cancel();
    for (final c in _roomControllers.values) {
      c.close();
    }
    for (final c in _participantsControllers.values) {
      c.close();
    }
    for (final c in _messagesControllers.values) {
      c.close();
    }
  }
}
