class WatchPartyParticipantModel {
  final String uid;
  final String displayName;
  final String photoUrl;
  final String role; // 'host' or 'member'
  final bool canControl; // Whether this member has permission to play/pause/seek/change video
  final bool isMuted;
  final bool isVideoOff;
  final bool isOnline;
  final bool isSpeaking;
  final DateTime joinedAt;

  WatchPartyParticipantModel({
    required this.uid,
    required this.displayName,
    this.photoUrl = '',
    this.role = 'member',
    this.canControl = false,
    this.isMuted = true,
    this.isVideoOff = true,
    this.isOnline = true,
    this.isSpeaking = false,
    required this.joinedAt,
  });

  bool get isHost => role == 'host';
  bool get hasPlaybackControl => isHost || canControl;

  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'displayName': displayName,
      'photoUrl': photoUrl,
      'role': role,
      'canControl': canControl,
      'isMuted': isMuted,
      'isVideoOff': isVideoOff,
      'isOnline': isOnline,
      'isSpeaking': isSpeaking,
      'joinedAt': joinedAt.toIso8601String(),
    };
  }

  factory WatchPartyParticipantModel.fromMap(Map<String, dynamic> map, String id) {
    final role = map['role'] ?? ((map['isHost'] == true) ? 'host' : 'member');
    final isHost = role == 'host' || map['isHost'] == true;
    final canCtrl = map['canControl'] == true || isHost;

    return WatchPartyParticipantModel(
      uid: id.isNotEmpty ? id : (map['uid'] ?? map['userId'] ?? ''),
      displayName: map['displayName'] ?? map['userName'] ?? 'Member',
      photoUrl: map['photoUrl'] ?? map['userPhoto'] ?? '',
      role: isHost ? 'host' : 'member',
      canControl: canCtrl,
      isMuted: map['isMuted'] == true || map['isAudioMuted'] == true,
      isVideoOff: map['isVideoOff'] == true,
      isOnline: map['isOnline'] ?? true,
      isSpeaking: map['isSpeaking'] == true,
      joinedAt: map['joinedAt'] != null
          ? (map['joinedAt'] is int
              ? DateTime.fromMillisecondsSinceEpoch(map['joinedAt'])
              : (DateTime.tryParse(map['joinedAt'].toString()) ?? DateTime.now()))
          : DateTime.now(),
    );
  }

  WatchPartyParticipantModel copyWith({
    String? displayName,
    String? photoUrl,
    String? role,
    bool? canControl,
    bool? isMuted,
    bool? isVideoOff,
    bool? isOnline,
    bool? isSpeaking,
  }) {
    return WatchPartyParticipantModel(
      uid: uid,
      displayName: displayName ?? this.displayName,
      photoUrl: photoUrl ?? this.photoUrl,
      role: role ?? this.role,
      canControl: canControl ?? this.canControl,
      isMuted: isMuted ?? this.isMuted,
      isVideoOff: isVideoOff ?? this.isVideoOff,
      isOnline: isOnline ?? this.isOnline,
      isSpeaking: isSpeaking ?? this.isSpeaking,
      joinedAt: joinedAt,
    );
  }
}

