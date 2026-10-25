class WatchPartyRoomModel {
  final String roomId;
  final String roomCode;
  final String hostId;
  final String hostName;
  final String hostPhoto;
  final String? guestId;
  final String? guestName;
  final String? guestPhoto;
  final int participantCount;
  final String status; // 'waiting', 'active', 'ended'
  final String videoTitle;
  final String originalUrl;
  final String playableUrl;
  final Map<String, String> headers;
  final String videoType; // 'hls', 'mp4', 'youtube', 'direct'
  final bool isPlaying;
  final double currentPositionSeconds;
  final int lastActionTimestamp;
  final String lastUpdatedBy;
  final DateTime createdAt;
  final bool isAudioCallActive;
  final bool isVideoCallActive;

  // Systematic Public / Private & Permission Features
  final bool isPrivate;
  final String password;
  final int maxParticipants;
  final bool allowChat;
  final bool allowReactions;
  final bool onlyHostCanControl;
  final String videoCategory;
  final String videoThumbnail;
  final String videoDuration;
  final String videoDescription;

  WatchPartyRoomModel({
    required this.roomId,
    required this.roomCode,
    required this.hostId,
    required this.hostName,
    this.hostPhoto = '',
    this.guestId,
    this.guestName,
    this.guestPhoto,
    this.participantCount = 1,
    this.status = 'waiting',
    this.videoTitle = '',
    this.originalUrl = '',
    this.playableUrl = '',
    this.headers = const {},
    this.videoType = 'direct',
    this.isPlaying = false,
    this.currentPositionSeconds = 0.0,
    required this.lastActionTimestamp,
    this.lastUpdatedBy = '',
    required this.createdAt,
    this.isAudioCallActive = true,
    this.isVideoCallActive = false,
    this.isPrivate = false,
    this.password = '',
    this.maxParticipants = 20,
    this.allowChat = true,
    this.allowReactions = true,
    this.onlyHostCanControl = false,
    this.videoCategory = 'Movie',
    this.videoThumbnail = '',
    this.videoDuration = '',
    this.videoDescription = '',
  });

  bool get isPasswordProtected => isPrivate && password.trim().isNotEmpty;
  bool get isActive => status == 'active';
  bool get isEnded => status == 'ended';

  Map<String, dynamic> toMap() {
    return {
      'roomId': roomId,
      'roomCode': roomCode,
      'hostId': hostId,
      'hostName': hostName,
      'hostPhoto': hostPhoto,
      'guestId': guestId,
      'guestName': guestName,
      'guestPhoto': guestPhoto,
      'participantCount': participantCount,
      'status': status,
      'videoTitle': videoTitle,
      'originalUrl': originalUrl,
      'playableUrl': playableUrl,
      'headers': headers,
      'videoType': videoType,
      'isPlaying': isPlaying,
      'currentPositionSeconds': currentPositionSeconds,
      'lastActionTimestamp': lastActionTimestamp,
      'lastUpdatedBy': lastUpdatedBy,
      'createdAt': createdAt.toIso8601String(),
      'isAudioCallActive': isAudioCallActive,
      'isVideoCallActive': isVideoCallActive,
      'isPrivate': isPrivate,
      'password': password,
      'maxParticipants': maxParticipants,
      'allowChat': allowChat,
      'allowReactions': allowReactions,
      'onlyHostCanControl': onlyHostCanControl,
      'videoCategory': videoCategory,
      'videoThumbnail': videoThumbnail,
      'videoDuration': videoDuration,
      'videoDescription': videoDescription,
    };
  }

  factory WatchPartyRoomModel.fromMap(Map<String, dynamic> map, String docId) {
    final effectiveDocId = docId.isNotEmpty ? docId : (map['roomId'] ?? map['id'] ?? '');
    String effectiveCode = map['roomCode'] ?? '';
    if (effectiveCode.isEmpty && effectiveDocId.isNotEmpty) {
      effectiveCode = effectiveDocId.replaceFirst('party_', '');
    }

    DateTime parsedCreatedAt = DateTime.now();
    if (map['createdAt'] != null) {
      if (map['createdAt'] is int) {
        parsedCreatedAt = DateTime.fromMillisecondsSinceEpoch(map['createdAt'] as int);
      } else if (map['createdAt'] is String) {
        parsedCreatedAt = DateTime.tryParse(map['createdAt']) ?? DateTime.now();
      }
    }

    final playUrl = map['playableUrl'] ?? map['videoUrl'] ?? map['originalUrl'] ?? '';
    final origUrl = map['originalUrl'] ?? map['videoUrl'] ?? playUrl;

    return WatchPartyRoomModel(
      roomId: effectiveDocId,
      roomCode: effectiveCode,
      hostId: map['hostId'] ?? '',
      hostName: map['hostName'] ?? 'Host',
      hostPhoto: map['hostPhoto'] ?? '',
      guestId: map['guestId'],
      guestName: map['guestName'],
      guestPhoto: map['guestPhoto'],
      participantCount: (map['participantCount'] as num?)?.toInt() ?? 1,
      status: map['status'] ?? 'active',
      videoTitle: map['videoTitle'] ?? '',
      originalUrl: origUrl,
      playableUrl: playUrl,
      headers: Map<String, String>.from(map['headers'] ?? {}),
      videoType: map['videoType'] ?? 'direct',
      isPlaying: map['isPlaying'] ?? false,
      currentPositionSeconds: (map['currentPositionSeconds'] as num?)?.toDouble() ??
          (map['currentPos'] as num?)?.toDouble() ??
          0.0,
      lastActionTimestamp: (map['lastActionTimestamp'] as num?)?.toInt() ??
          (map['lastActionAt'] as num?)?.toInt() ??
          DateTime.now().millisecondsSinceEpoch,
      lastUpdatedBy: map['lastUpdatedBy'] ?? '',
      createdAt: parsedCreatedAt,
      isAudioCallActive: map['isAudioCallActive'] ?? true,
      isVideoCallActive: map['isVideoCallActive'] ?? false,
      isPrivate: map['isPrivate'] ?? false,
      password: map['password'] ?? '',
      maxParticipants: (map['maxParticipants'] as num?)?.toInt() ?? 20,
      allowChat: map['allowChat'] ?? true,
      allowReactions: map['allowReactions'] ?? true,
      onlyHostCanControl: map['onlyHostCanControl'] ?? false,
      videoCategory: map['videoCategory'] ?? 'Movie',
      videoThumbnail: map['videoThumbnail'] ?? '',
      videoDuration: map['videoDuration'] ?? '',
      videoDescription: map['videoDescription'] ?? '',
    );
  }

  WatchPartyRoomModel copyWith({
    String? status,
    String? guestId,
    String? guestName,
    String? guestPhoto,
    int? participantCount,
    String? videoTitle,
    String? originalUrl,
    String? playableUrl,
    Map<String, String>? headers,
    String? videoType,
    bool? isPlaying,
    double? currentPositionSeconds,
    int? lastActionTimestamp,
    String? lastUpdatedBy,
    bool? isAudioCallActive,
    bool? isVideoCallActive,
    bool? isPrivate,
    String? password,
    int? maxParticipants,
    bool? allowChat,
    bool? allowReactions,
    bool? onlyHostCanControl,
    String? videoCategory,
    String? videoThumbnail,
    String? videoDuration,
    String? videoDescription,
  }) {
    return WatchPartyRoomModel(
      roomId: roomId,
      roomCode: roomCode,
      hostId: hostId,
      hostName: hostName,
      hostPhoto: hostPhoto,
      guestId: guestId ?? this.guestId,
      guestName: guestName ?? this.guestName,
      guestPhoto: guestPhoto ?? this.guestPhoto,
      participantCount: participantCount ?? this.participantCount,
      status: status ?? this.status,
      videoTitle: videoTitle ?? this.videoTitle,
      originalUrl: originalUrl ?? this.originalUrl,
      playableUrl: playableUrl ?? this.playableUrl,
      headers: headers ?? this.headers,
      videoType: videoType ?? this.videoType,
      isPlaying: isPlaying ?? this.isPlaying,
      currentPositionSeconds: currentPositionSeconds ?? this.currentPositionSeconds,
      lastActionTimestamp: lastActionTimestamp ?? this.lastActionTimestamp,
      lastUpdatedBy: lastUpdatedBy ?? this.lastUpdatedBy,
      createdAt: createdAt,
      isAudioCallActive: isAudioCallActive ?? this.isAudioCallActive,
      isVideoCallActive: isVideoCallActive ?? this.isVideoCallActive,
      isPrivate: isPrivate ?? this.isPrivate,
      password: password ?? this.password,
      maxParticipants: maxParticipants ?? this.maxParticipants,
      allowChat: allowChat ?? this.allowChat,
      allowReactions: allowReactions ?? this.allowReactions,
      onlyHostCanControl: onlyHostCanControl ?? this.onlyHostCanControl,
      videoCategory: videoCategory ?? this.videoCategory,
      videoThumbnail: videoThumbnail ?? this.videoThumbnail,
      videoDuration: videoDuration ?? this.videoDuration,
      videoDescription: videoDescription ?? this.videoDescription,
    );
  }
}
