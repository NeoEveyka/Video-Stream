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
  });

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
    };
  }

  factory WatchPartyRoomModel.fromMap(Map<String, dynamic> map, String docId) {
    return WatchPartyRoomModel(
      roomId: docId,
      roomCode: map['roomCode'] ?? '',
      hostId: map['hostId'] ?? '',
      hostName: map['hostName'] ?? 'Host',
      hostPhoto: map['hostPhoto'] ?? '',
      guestId: map['guestId'],
      guestName: map['guestName'],
      guestPhoto: map['guestPhoto'],
      participantCount: (map['participantCount'] as num?)?.toInt() ?? 1,
      status: map['status'] ?? 'waiting',
      videoTitle: map['videoTitle'] ?? '',
      originalUrl: map['originalUrl'] ?? '',
      playableUrl: map['playableUrl'] ?? '',
      headers: Map<String, String>.from(map['headers'] ?? {}),
      videoType: map['videoType'] ?? 'direct',
      isPlaying: map['isPlaying'] ?? false,
      currentPositionSeconds: (map['currentPositionSeconds'] as num?)?.toDouble() ?? 0.0,
      lastActionTimestamp: map['lastActionTimestamp'] ?? DateTime.now().millisecondsSinceEpoch,
      lastUpdatedBy: map['lastUpdatedBy'] ?? '',
      createdAt: map['createdAt'] != null
          ? DateTime.tryParse(map['createdAt']) ?? DateTime.now()
          : DateTime.now(),
      isAudioCallActive: map['isAudioCallActive'] ?? true,
      isVideoCallActive: map['isVideoCallActive'] ?? false,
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
    );
  }
}
