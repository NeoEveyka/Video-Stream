enum DirectCallType {
  audio,
  video,
}

enum DirectCallStatus {
  calling,
  ringing,
  connected,
  ended,
  declined,
  missed,
}

class CallSessionModel {
  final String callId;
  final String callerId;
  final String callerName;
  final String callerPhoto;
  final String receiverId;
  final String receiverName;
  final String receiverPhoto;
  final DirectCallType callType;
  final DirectCallStatus status;
  final DateTime createdAt;
  final DateTime? startedAt;
  final DateTime? endedAt;
  final int durationSeconds;

  CallSessionModel({
    required this.callId,
    required this.callerId,
    required this.callerName,
    this.callerPhoto = '',
    required this.receiverId,
    required this.receiverName,
    this.receiverPhoto = '',
    this.callType = DirectCallType.audio,
    this.status = DirectCallStatus.calling,
    required this.createdAt,
    this.startedAt,
    this.endedAt,
    this.durationSeconds = 0,
  });

  Map<String, dynamic> toMap() {
    return {
      'callId': callId,
      'callerId': callerId,
      'callerName': callerName,
      'callerPhoto': callerPhoto,
      'receiverId': receiverId,
      'receiverName': receiverName,
      'receiverPhoto': receiverPhoto,
      'callType': callType.name,
      'status': status.name,
      'createdAt': createdAt.toIso8601String(),
      'startedAt': startedAt?.toIso8601String(),
      'endedAt': endedAt?.toIso8601String(),
      'durationSeconds': durationSeconds,
      'participants': [callerId, receiverId],
    };
  }

  factory CallSessionModel.fromMap(Map<String, dynamic> map, String docId) {
    DateTime parseTime(dynamic val) {
      if (val is String) return DateTime.tryParse(val) ?? DateTime.now();
      return DateTime.now();
    }

    DirectCallType parseType(String? t) {
      return t == 'video' ? DirectCallType.video : DirectCallType.audio;
    }

    DirectCallStatus parseStatus(String? s) {
      switch (s) {
        case 'ringing':
          return DirectCallStatus.ringing;
        case 'connected':
          return DirectCallStatus.connected;
        case 'ended':
          return DirectCallStatus.ended;
        case 'declined':
          return DirectCallStatus.declined;
        case 'missed':
          return DirectCallStatus.missed;
        default:
          return DirectCallStatus.calling;
      }
    }

    return CallSessionModel(
      callId: docId,
      callerId: map['callerId'] ?? '',
      callerName: map['callerName'] ?? 'Caller',
      callerPhoto: map['callerPhoto'] ?? '',
      receiverId: map['receiverId'] ?? '',
      receiverName: map['receiverName'] ?? 'Receiver',
      receiverPhoto: map['receiverPhoto'] ?? '',
      callType: parseType(map['callType']),
      status: parseStatus(map['status']),
      createdAt: parseTime(map['createdAt']),
      startedAt: map['startedAt'] != null ? parseTime(map['startedAt']) : null,
      endedAt: map['endedAt'] != null ? parseTime(map['endedAt']) : null,
      durationSeconds: (map['durationSeconds'] as int?) ?? 0,
    );
  }

  CallSessionModel copyWith({
    String? callId,
    String? callerId,
    String? callerName,
    String? callerPhoto,
    String? receiverId,
    String? receiverName,
    String? receiverPhoto,
    DirectCallType? callType,
    DirectCallStatus? status,
    DateTime? createdAt,
    DateTime? startedAt,
    DateTime? endedAt,
    int? durationSeconds,
  }) {
    return CallSessionModel(
      callId: callId ?? this.callId,
      callerId: callerId ?? this.callerId,
      callerName: callerName ?? this.callerName,
      callerPhoto: callerPhoto ?? this.callerPhoto,
      receiverId: receiverId ?? this.receiverId,
      receiverName: receiverName ?? this.receiverName,
      receiverPhoto: receiverPhoto ?? this.receiverPhoto,
      callType: callType ?? this.callType,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      startedAt: startedAt ?? this.startedAt,
      endedAt: endedAt ?? this.endedAt,
      durationSeconds: durationSeconds ?? this.durationSeconds,
    );
  }
}
