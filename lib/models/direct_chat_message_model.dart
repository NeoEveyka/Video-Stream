enum DirectMessageType {
  text,
  image,
  video,
  audio,
  callLog,
  watchPartyInvite,
  linkShare,
  connectionRequest,
  connectionAccepted,
}

enum MessageDeliveryStatus {
  sending,
  sent,
  delivered,
  read,
}

class DirectChatMessageModel {
  final String id;
  final String chatId;
  final String senderId;
  final String senderName;
  final String senderPhoto;
  final String receiverId;
  final String text;
  final DirectMessageType type;
  final String? mediaUrl; // Cloudflare R2 URL
  final String? localFilePath; // Device offline path
  final DateTime? expiresAt; // 7-day R2 expiry timestamp
  final int? mediaDurationSeconds; // For video/audio (max 30 mins = 1800s)
  final int? fileSizeBytes;
  final MessageDeliveryStatus status;
  final DateTime timestamp;

  // Quoted Reply Fields
  final String? replyToMessageId;
  final String? replyToText;
  final String? replyToSenderName;

  // Emoji Reactions: Map<userId, emoji>
  final Map<String, String> reactions;

  // Soft deletion
  final bool isDeleted;

  // Extra metadata (e.g. roomCode, videoTitle, videoUrl for watch party/link sharing)
  final Map<String, dynamic>? extraData;

  DirectChatMessageModel({
    required this.id,
    required this.chatId,
    required this.senderId,
    required this.senderName,
    this.senderPhoto = '',
    required this.receiverId,
    required this.text,
    this.type = DirectMessageType.text,
    this.mediaUrl,
    this.localFilePath,
    this.expiresAt,
    this.mediaDurationSeconds,
    this.fileSizeBytes,
    this.status = MessageDeliveryStatus.sent,
    required this.timestamp,
    this.replyToMessageId,
    this.replyToText,
    this.replyToSenderName,
    this.reactions = const {},
    this.isDeleted = false,
    this.extraData,
  });

  /// Check if the 7-day cloud link has expired
  bool get isCloudExpired {
    if (expiresAt == null) return false;
    return DateTime.now().isAfter(expiresAt!);
  }

  /// Has valid offline local file on phone
  bool get hasLocalFile => localFilePath != null && localFilePath!.isNotEmpty;

  /// Compatibility aliases
  String get recipientId => receiverId;
  DateTime get createdAt => timestamp;

  /// Check if this message is quoting another message
  bool get isReplying =>
      replyToMessageId != null && replyToMessageId!.isNotEmpty;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'chatId': chatId,
      'senderId': senderId,
      'senderName': senderName,
      'senderPhoto': senderPhoto,
      'receiverId': receiverId,
      'text': text,
      'type': type.name,
      'mediaUrl': mediaUrl,
      'localFilePath': localFilePath,
      'expiresAt': expiresAt?.toIso8601String(),
      'mediaDurationSeconds': mediaDurationSeconds,
      'fileSizeBytes': fileSizeBytes,
      'status': status.name,
      'timestamp': timestamp.toIso8601String(),
      'replyToMessageId': replyToMessageId,
      'replyToText': replyToText,
      'replyToSenderName': replyToSenderName,
      'reactions': reactions,
      'isDeleted': isDeleted,
      'extraData': extraData,
    };
  }

  factory DirectChatMessageModel.fromMap(
      Map<String, dynamic> map, String docId) {
    DateTime parseTime(dynamic val) {
      if (val is String) return DateTime.tryParse(val) ?? DateTime.now();
      return DateTime.now();
    }

    DirectMessageType parseType(String? t) {
      switch (t) {
        case 'image':
          return DirectMessageType.image;
        case 'video':
          return DirectMessageType.video;
        case 'audio':
          return DirectMessageType.audio;
        case 'callLog':
          return DirectMessageType.callLog;
        case 'watchPartyInvite':
          return DirectMessageType.watchPartyInvite;
        case 'linkShare':
          return DirectMessageType.linkShare;
        case 'connectionRequest':
          return DirectMessageType.connectionRequest;
        case 'connectionAccepted':
          return DirectMessageType.connectionAccepted;
        default:
          return DirectMessageType.text;
      }
    }

    MessageDeliveryStatus parseStatus(String? s) {
      switch (s) {
        case 'sending':
          return MessageDeliveryStatus.sending;
        case 'delivered':
          return MessageDeliveryStatus.delivered;
        case 'read':
          return MessageDeliveryStatus.read;
        default:
          return MessageDeliveryStatus.sent;
      }
    }

    Map<String, String> parseReactions(dynamic val) {
      if (val is Map) {
        return val.map((k, v) => MapEntry(k.toString(), v.toString()));
      }
      return {};
    }

    return DirectChatMessageModel(
      id: docId,
      chatId: map['chatId'] ?? '',
      senderId: map['senderId'] ?? '',
      senderName: map['senderName'] ?? '',
      senderPhoto: map['senderPhoto'] ?? '',
      receiverId: map['receiverId'] ?? '',
      text: map['text'] ?? '',
      type: parseType(map['type']),
      mediaUrl: map['mediaUrl'],
      localFilePath: map['localFilePath'],
      expiresAt: map['expiresAt'] != null ? parseTime(map['expiresAt']) : null,
      mediaDurationSeconds: map['mediaDurationSeconds'] as int?,
      fileSizeBytes: map['fileSizeBytes'] as int?,
      status: parseStatus(map['status']),
      timestamp: parseTime(map['timestamp']),
      replyToMessageId: map['replyToMessageId'] as String?,
      replyToText: map['replyToText'] as String?,
      replyToSenderName: map['replyToSenderName'] as String?,
      reactions: parseReactions(map['reactions']),
      isDeleted: (map['isDeleted'] as bool?) ?? false,
      extraData: map['extraData'] as Map<String, dynamic>?,
    );
  }

  DirectChatMessageModel copyWith({
    String? id,
    String? chatId,
    String? senderId,
    String? senderName,
    String? senderPhoto,
    String? receiverId,
    String? text,
    DirectMessageType? type,
    String? mediaUrl,
    String? localFilePath,
    DateTime? expiresAt,
    int? mediaDurationSeconds,
    int? fileSizeBytes,
    MessageDeliveryStatus? status,
    DateTime? timestamp,
    String? replyToMessageId,
    String? replyToText,
    String? replyToSenderName,
    Map<String, String>? reactions,
    bool? isDeleted,
    Map<String, dynamic>? extraData,
  }) {
    return DirectChatMessageModel(
      id: id ?? this.id,
      chatId: chatId ?? this.chatId,
      senderId: senderId ?? this.senderId,
      senderName: senderName ?? this.senderName,
      senderPhoto: senderPhoto ?? this.senderPhoto,
      receiverId: receiverId ?? this.receiverId,
      text: text ?? this.text,
      type: type ?? this.type,
      mediaUrl: mediaUrl ?? this.mediaUrl,
      localFilePath: localFilePath ?? this.localFilePath,
      expiresAt: expiresAt ?? this.expiresAt,
      mediaDurationSeconds: mediaDurationSeconds ?? this.mediaDurationSeconds,
      fileSizeBytes: fileSizeBytes ?? this.fileSizeBytes,
      status: status ?? this.status,
      timestamp: timestamp ?? this.timestamp,
      replyToMessageId: replyToMessageId ?? this.replyToMessageId,
      replyToText: replyToText ?? this.replyToText,
      replyToSenderName: replyToSenderName ?? this.replyToSenderName,
      reactions: reactions ?? this.reactions,
      isDeleted: isDeleted ?? this.isDeleted,
      extraData: extraData ?? this.extraData,
    );
  }
}
